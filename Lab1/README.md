# NT548 Lab 1 · Hạ tầng AWS với Terraform và CloudFormation

Bài lab có hai bản triển khai cùng mô hình hạ tầng. Mỗi bản chia thành ba module `network`, `security` và `compute`.

| Thành phần | Cấu hình mặc định |
| --- | --- |
| VPC | `10.10.0.0/16`, DNS bật, một Availability Zone |
| Public subnet | `10.10.1.0/24`, route mặc định qua Internet Gateway, chứa bastion EC2 và NAT Gateway |
| Private subnet | `10.10.2.0/24`, route mặc định qua NAT Gateway, chứa EC2 chỉ có IPv4 riêng |
| SSH | Bastion mở TCP 22 cho một IPv4 `/32`. Private EC2 mở TCP 22 cho security group của bastion. |
| EC2 | Hai máy `t3.micro`, Amazon Linux 2023 x86_64, ổ gốc gp3 mã hóa và IMDSv2 |

AWS tự tạo security group `default` cùng VPC. Terraform quản lý group này với bộ quy tắc trống. CloudFormation lấy ID của group do VPC tạo. Hai EC2 dùng security group riêng.

Các ngoại lệ Checkov phục vụ Lab 2 được ghi ngay trên từng tài nguyên Terraform. Mô hình lab dùng một bastion có IPv4 công cộng, outbound IPv4 để kiểm thử đường mạng, giám sát EC2 cơ bản và mặc định EBS theo loại máy. Các EC2 không cần quyền gọi AWS API. Phạm vi bài thực hành gồm hạ tầng kết nối, nên VPC Flow Logs được để ngoài cấu hình này.

## Kiểm tra mã nguồn cục bộ

Chạy các lệnh từ thư mục `Lab1`. Cần Terraform 1.7 trở lên và cfn-lint để kiểm tra template. `terraform init` tải provider, còn `terraform test` dùng provider giả lập.

```powershell
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
terraform -chdir=terraform test
python -m unittest discover -s tests
python -m pip install cfn-lint
cfn-lint cloudformation/template.yaml cloudformation/modules/network.yaml cloudformation/modules/security.yaml cloudformation/modules/compute.yaml
```

Ba nested stack dùng ngoại lệ `W3002` cho `TemplateURL` trỏ đến tệp cục bộ. Lệnh `aws cloudformation package` chuyển các đường dẫn này thành URL S3 khi triển khai. [Tài liệu AWS về đóng gói nested stack](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/using-cfn-nested-stacks.html)

## Triển khai khi sẵn sàng

Cần AWS CLI v2, quyền tạo tài nguyên AWS của bài lab, một EC2 key pair có sẵn ở region đã chọn và IPv4 công cộng hiện tại của máy truy cập. Ví dụ dùng PowerShell và region `ap-southeast-1`. Thay giá trị minh họa bằng thông tin của bạn và chọn một cách triển khai cho mỗi lượt thực hành.

### Terraform

```powershell
Copy-Item terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Chỉnh `key_name` và `ssh_cidr` trong `terraform/terraform.tfvars`. Có thể đặt `aws_region` và `instance_type` trong cùng tệp để đổi mặc định.

```powershell
terraform -chdir=terraform init
terraform -chdir=terraform plan -out=lab1.tfplan
terraform -chdir=terraform apply lab1.tfplan
terraform -chdir=terraform output
```

Terraform giữ AMI của EC2 đang chạy khi AMI mặc định trên AWS thay đổi. Để nâng AMI có chủ đích, lập plan với `-replace=module.compute.aws_instance.public` hoặc `-replace=module.compute.aws_instance.private`, rồi xem lại plan trước khi áp dụng.

### CloudFormation

Dùng một bucket S3 có sẵn cùng region để lưu các template con. Trong EC2 Console, mở **AMI Catalog** tại region đó, chọn Amazon Linux 2023 bản x86_64 rồi sao chép AMI ID. Điền ID đó vào tham số `AmiId` khi tạo stack trên CloudFormation Console hoặc vào `$AmiId` khi dùng CLI. Giữ cùng ID khi cập nhật stack. Nếu chuyển stack cũ sang template mới, lấy AMI ID từ EC2 đang chạy. [Cách tìm AMI trong EC2 Console](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/finding-an-ami.html)

```powershell
$Region = 'ap-southeast-1'
$Bucket = 'ten-bucket-artifacts-cua-ban'
$KeyName = 'my-existing-ec2-key'
$SshCidr = '203.0.113.10/32'
$AmiId = 'ami-...' # Thay bằng ID Amazon Linux 2023 x86_64 đã chọn.

aws cloudformation package --template-file cloudformation/template.yaml --s3-bucket $Bucket --s3-prefix nt548-lab1 --output-template-file cloudformation/packaged.yaml --region $Region
aws cloudformation deploy --template-file cloudformation/packaged.yaml --stack-name nt548-lab1 --parameter-overrides "KeyName=$KeyName" "SshCidr=$SshCidr" "AmiId=$AmiId" --region $Region
aws cloudformation describe-stacks --stack-name nt548-lab1 --region $Region --query 'Stacks[0].Outputs'
```

## Test case sau triển khai

Script Python 3 đọc output của bản vừa triển khai rồi dùng AWS CLI để kiểm tra VPC, subnet, Internet Gateway, NAT Gateway, hai route table, ba security group và hai EC2. Script in `PASS` hoặc `FAIL` và trả mã lỗi nếu một kiểm tra thất bại.

```powershell
# Nếu dùng Terraform
python tests/verify.py --terraform-dir terraform

# Nếu dùng CloudFormation
python tests/verify.py --stack-name nt548-lab1 --region ap-southeast-1
```

Kiểm tra SSH và lưu lượng thực tế bằng OpenSSH. Điền IP từ các output `public_ip`/`PublicIp` và `private_ip`/`PrivateIp`. Thêm cấu hình sau vào `~/.ssh/config`, đồng thời điền đường dẫn đến private key trên máy của bạn.

```sshconfig
Host lab1-public
    HostName <PUBLIC_IP>
    User ec2-user
    IdentityFile ~/.ssh/nt548-key.pem
    IdentitiesOnly yes

Host lab1-private
    HostName <PRIVATE_IP>
    User ec2-user
    IdentityFile ~/.ssh/nt548-key.pem
    IdentitiesOnly yes
    ProxyJump lab1-public
```

| Ca kiểm tra | Lệnh | Kết quả mong đợi |
| --- | --- | --- |
| SSH vào bastion | `ssh lab1-public hostname` | Trả về hostname của bastion từ IP `/32` đã cấu hình |
| SSH vào private EC2 | `ssh lab1-private hostname` | Trả về hostname của private EC2 qua bastion |
| Private EC2 ra Internet qua NAT | `ssh lab1-private curl -fsS --max-time 10 https://checkip.amazonaws.com` | Trả về IPv4 công cộng của NAT Gateway mà script in ra |

Lưu output, kết quả test và ảnh minh chứng cho báo cáo Word sau khi triển khai.

## Dọn tài nguyên sau khi thực hành

NAT Gateway và IPv4 công cộng có thể phát sinh phí. Chạy lệnh tương ứng với cách triển khai đã chọn. [Bảng giá Amazon VPC](https://aws.amazon.com/vpc/pricing/)

```powershell
# Nếu dùng Terraform
terraform -chdir=terraform destroy

# Nếu dùng CloudFormation
aws cloudformation delete-stack --stack-name nt548-lab1 --region ap-southeast-1
aws cloudformation wait stack-delete-complete --stack-name nt548-lab1 --region ap-southeast-1
```

Với CloudFormation, các template đã đóng gói nằm trong prefix `nt548-lab1` của bucket S3. Có thể xóa các tệp đó sau khi stack đã xóa xong.
