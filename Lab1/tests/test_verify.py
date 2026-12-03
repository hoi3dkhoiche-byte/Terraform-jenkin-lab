import io
import unittest
from contextlib import redirect_stdout

from verify import verify


class VerifyTests(unittest.TestCase):
    def setUp(self):
        self.outputs = {
            "vpc_id": "vpc-lab",
            "default_security_group_id": "sg-default",
            "public_subnet_id": "subnet-public",
            "private_subnet_id": "subnet-private",
            "internet_gateway_id": "igw-lab",
            "nat_gateway_id": "nat-lab",
            "public_route_table_id": "rtb-public",
            "private_route_table_id": "rtb-private",
            "public_security_group_id": "sg-public",
            "private_security_group_id": "sg-private",
            "public_instance_id": "i-public",
            "private_instance_id": "i-private",
            "ssh_cidr": "203.0.113.10/32",
            "public_ip": "203.0.113.20",
            "private_ip": "10.10.2.10",
        }

        self.public_ssh = {
            "IpProtocol": "tcp", "FromPort": 22, "ToPort": 22,
            "IpRanges": [{"CidrIp": self.outputs["ssh_cidr"]}],
        }
        private_ssh = {
            "IpProtocol": "tcp", "FromPort": 22, "ToPort": 22,
            "UserIdGroupPairs": [{"GroupId": "sg-public"}],
        }
        default_route = {"DestinationCidrBlock": "0.0.0.0/0", "State": "active"}
        self.private_route = {**default_route, "NatGatewayId": "nat-lab"}
        instance = {"State": {"Name": "running"}, "MetadataOptions": {"HttpTokens": "required"}}

        self.responses = {
            "describe-vpcs": {"Vpcs": [{"State": "available", "CidrBlock": "10.10.0.0/16"}]},
            "describe-subnets": {"Subnets": [
                {
                    "SubnetId": subnet_id, "VpcId": "vpc-lab", "State": "available",
                    "AvailabilityZone": "ap-southeast-1a", "CidrBlock": cidr,
                }
                for subnet_id, cidr in (("subnet-public", "10.10.1.0/24"), ("subnet-private", "10.10.2.0/24"))
            ]},
            "describe-internet-gateways": {"InternetGateways": [
                {"Attachments": [{"VpcId": "vpc-lab", "State": "available"}]},
            ]},
            "describe-nat-gateways": {"NatGateways": [
                {
                    "State": "available", "SubnetId": "subnet-public",
                    "NatGatewayAddresses": [{"PublicIp": "203.0.113.30"}],
                },
            ]},
            "describe-route-tables": {"RouteTables": [
                {
                    "RouteTableId": "rtb-public", "Associations": [{"SubnetId": "subnet-public"}],
                    "Routes": [{**default_route, "GatewayId": "igw-lab"}],
                },
                {
                    "RouteTableId": "rtb-private", "Associations": [{"SubnetId": "subnet-private"}],
                    "Routes": [self.private_route],
                },
            ]},
            "describe-security-groups": {"SecurityGroups": [
                {"GroupId": "sg-default", "VpcId": "vpc-lab", "GroupName": "default"},
                {"GroupId": "sg-public", "IpPermissions": [self.public_ssh]},
                {"GroupId": "sg-private", "IpPermissions": [private_ssh]},
            ]},
            "describe-instances": {"Reservations": [{"Instances": [
                {
                    **instance, "InstanceId": "i-public", "SubnetId": "subnet-public",
                    "PublicIpAddress": self.outputs["public_ip"], "SecurityGroups": [{"GroupId": "sg-public"}],
                },
                {
                    **instance, "InstanceId": "i-private", "SubnetId": "subnet-private",
                    "PrivateIpAddress": self.outputs["private_ip"], "SecurityGroups": [{"GroupId": "sg-private"}],
                },
            ]}]},
        }

    def fake_aws(self, service, operation, *_args):
        self.assertEqual(service, "ec2")
        return self.responses[operation]

    def verify_output(self):
        with redirect_stdout(io.StringIO()) as stream:
            result = verify(self.fake_aws, self.outputs)
        return result, stream.getvalue()

    def test_passes_valid_topology(self):
        result, output = self.verify_output()
        self.assertEqual(result, 0)
        self.assertNotIn("FAIL ", output)

    def test_rejects_open_bastion_ssh(self):
        self.public_ssh["IpRanges"] = [{"CidrIp": "0.0.0.0/0"}]
        result, output = self.verify_output()
        self.assertEqual(result, 1)
        self.assertIn("FAIL Public Security Group", output)

    def test_rejects_wrong_private_route(self):
        self.private_route["NatGatewayId"] = "nat-other"
        result, output = self.verify_output()
        self.assertEqual(result, 1)
        self.assertIn("FAIL Private subnet default route", output)
