"""Read-only AWS checks for the Terraform or CloudFormation Lab 1 deployment."""

import argparse
import ipaddress
import json
import subprocess
import sys


def run_json(*command):
    result = subprocess.run(command, capture_output=True, encoding="utf-8", check=True)
    return json.loads(result.stdout)


def check_routes(table, subnet_id, target_key, target_id):
    associated = any(item.get("SubnetId") == subnet_id for item in table["Associations"])
    default_routes = [route for route in table["Routes"] if route.get("DestinationCidrBlock") == "0.0.0.0/0"]
    return (
        associated
        and len(default_routes) == 1
        and default_routes[0].get(target_key) == target_id
        and default_routes[0]["State"] == "active"
    )


def only_ssh_from(group, *, cidr=None, source_group_id=None):
    permissions = group["IpPermissions"]
    if len(permissions) != 1:
        return False

    rule = permissions[0]
    ipv4_sources = [item["CidrIp"] for item in rule.get("IpRanges", [])]
    group_sources = [item["GroupId"] for item in rule.get("UserIdGroupPairs", [])]
    return (
        rule.get("IpProtocol") == "tcp"
        and rule.get("FromPort") == rule.get("ToPort") == 22
        and ipv4_sources == ([cidr] if cidr else [])
        and group_sources == ([source_group_id] if source_group_id else [])
        and not rule.get("Ipv6Ranges")
        and not rule.get("PrefixListIds")
    )


def verify(aws, outputs):
    vpc_id = outputs["vpc_id"]
    public_subnet_id = outputs["public_subnet_id"]
    private_subnet_id = outputs["private_subnet_id"]
    igw_id = outputs["internet_gateway_id"]
    nat_id = outputs["nat_gateway_id"]
    public_group_id = outputs["public_security_group_id"]
    private_group_id = outputs["private_security_group_id"]
    default_group_id = outputs["default_security_group_id"]

    vpc = aws("ec2", "describe-vpcs", "--vpc-ids", vpc_id)["Vpcs"][0]
    subnets = aws(
        "ec2", "describe-subnets", "--subnet-ids", public_subnet_id, private_subnet_id
    )["Subnets"]
    subnets_by_id = {subnet["SubnetId"]: subnet for subnet in subnets}
    public_subnet = subnets_by_id[public_subnet_id]
    private_subnet = subnets_by_id[private_subnet_id]
    vpc_network = ipaddress.ip_network(vpc["CidrBlock"])
    public_network = ipaddress.ip_network(public_subnet["CidrBlock"])
    private_network = ipaddress.ip_network(private_subnet["CidrBlock"])

    igw = aws("ec2", "describe-internet-gateways", "--internet-gateway-ids", igw_id)[
        "InternetGateways"
    ][0]
    nat = aws("ec2", "describe-nat-gateways", "--nat-gateway-ids", nat_id)["NatGateways"][0]
    nat_addresses = [address["PublicIp"] for address in nat["NatGatewayAddresses"] if address.get("PublicIp")]

    public_table_id = outputs["public_route_table_id"]
    private_table_id = outputs["private_route_table_id"]
    tables = aws(
        "ec2", "describe-route-tables", "--route-table-ids", public_table_id, private_table_id
    )["RouteTables"]
    tables_by_id = {table["RouteTableId"]: table for table in tables}

    groups = aws(
        "ec2", "describe-security-groups", "--group-ids", default_group_id, public_group_id, private_group_id
    )
    groups_by_id = {group["GroupId"]: group for group in groups["SecurityGroups"]}

    public_instance_id = outputs["public_instance_id"]
    private_instance_id = outputs["private_instance_id"]
    instances = aws("ec2", "describe-instances", "--instance-ids", public_instance_id, private_instance_id)
    instances_by_id = {
        instance["InstanceId"]: instance
        for reservation in instances["Reservations"]
        for instance in reservation["Instances"]
    }
    public_instance = instances_by_id[public_instance_id]
    private_instance = instances_by_id[private_instance_id]

    results = {
        "VPC is available": vpc["State"] == "available",
        "Public and private subnets are available in the VPC and share an AZ": (
            all(subnet["VpcId"] == vpc_id and subnet["State"] == "available" for subnet in subnets)
            and public_subnet["AvailabilityZone"] == private_subnet["AvailabilityZone"]
            and public_network.subnet_of(vpc_network)
            and private_network.subnet_of(vpc_network)
            and not public_network.overlaps(private_network)
        ),
        "Internet Gateway is attached to the VPC": any(
            item["VpcId"] == vpc_id and item["State"] == "available" for item in igw["Attachments"]
        ),
        "NAT Gateway is available in the public subnet with a public IPv4 address": (
            nat["State"] == "available" and nat["SubnetId"] == public_subnet_id and bool(nat_addresses)
        ),
        "Public subnet default route points to the Internet Gateway": check_routes(
            tables_by_id[public_table_id], public_subnet_id, "GatewayId", igw_id
        ),
        "Private subnet default route points to the NAT Gateway": check_routes(
            tables_by_id[private_table_id], private_subnet_id, "NatGatewayId", nat_id
        ),
        "Default Security Group belongs to the VPC": (
            groups_by_id[default_group_id]["VpcId"] == vpc_id
            and groups_by_id[default_group_id]["GroupName"] == "default"
        ),
        "Public Security Group permits inbound SSH only from the configured IPv4 address": (
            ipaddress.IPv4Network(outputs["ssh_cidr"]).prefixlen == 32
            and only_ssh_from(groups_by_id[public_group_id], cidr=outputs["ssh_cidr"])
        ),
        "Private Security Group permits inbound SSH only from the public Security Group": only_ssh_from(
            groups_by_id[private_group_id], source_group_id=public_group_id
        ),
        "Public EC2 is running in the public subnet with the expected IPv4 and Security Group": (
            public_instance["State"]["Name"] == "running"
            and public_instance["SubnetId"] == public_subnet_id
            and public_instance.get("PublicIpAddress") == outputs["public_ip"]
            and {group["GroupId"] for group in public_instance["SecurityGroups"]} == {public_group_id}
        ),
        "Private EC2 is running in the private subnet with only a private IPv4 and its Security Group": (
            private_instance["State"]["Name"] == "running"
            and private_instance["SubnetId"] == private_subnet_id
            and private_instance["PrivateIpAddress"] == outputs["private_ip"]
            and not private_instance.get("PublicIpAddress")
            and {group["GroupId"] for group in private_instance["SecurityGroups"]} == {private_group_id}
        ),
        "Both EC2 instances require IMDSv2": all(
            instance["MetadataOptions"]["HttpTokens"] == "required" for instance in instances_by_id.values()
        ),
    }

    for description, passed in results.items():
        print(f"{'PASS' if passed else 'FAIL'} {description}")
    if nat_addresses:
        print(f"NAT public IPv4: {', '.join(nat_addresses)}")
    return 0 if all(results.values()) else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--terraform-dir", help="Path to the deployed Terraform root, e.g. ./terraform")
    source.add_argument("--stack-name", help="Name of the deployed CloudFormation parent stack")
    parser.add_argument("--region", default="ap-southeast-1", help="CloudFormation region (default: ap-southeast-1)")
    args = parser.parse_args()

    region = args.region
    if args.terraform_dir:
        tf_output = run_json("terraform", f"-chdir={args.terraform_dir}", "output", "-json")
        region = tf_output["aws_region"]["value"]
        outputs = {name: value["value"] for name, value in tf_output.items()}

    def aws(*command):
        return run_json("aws", *command, "--region", region, "--output", "json", "--no-cli-pager")

    if args.stack_name:
        stack = aws("cloudformation", "describe-stacks", "--stack-name", args.stack_name)["Stacks"][0]
        stack_outputs = {item["OutputKey"]: item["OutputValue"] for item in stack["Outputs"]}
        outputs = {
            name: stack_outputs["".join(part.title() for part in name.split("_"))]
            for name in (
                "vpc_id", "default_security_group_id", "public_subnet_id", "private_subnet_id",
                "internet_gateway_id", "nat_gateway_id", "public_route_table_id", "private_route_table_id",
                "public_security_group_id", "private_security_group_id", "ssh_cidr", "public_instance_id",
                "private_instance_id", "public_ip", "private_ip",
            )
        }

    return verify(aws, outputs)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        sys.exit(f"AWS/Terraform command failed: {error.stderr.strip() or error}")
    except (OSError, ValueError, KeyError, IndexError) as error:
        sys.exit(f"Could not verify the deployment: {error}")
