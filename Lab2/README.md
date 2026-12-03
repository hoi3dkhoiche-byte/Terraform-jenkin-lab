# NT548 Lab 2 · CI/CD cho hạ tầng AWS và microservices

Terraform và CloudFormation dùng lại mô hình Lab 1 gồm một VPC, hai subnet cùng AZ, Internet Gateway, hai route table, NAT Gateway có Elastic IP, bastion EC2 và private EC2. Bastion nhận SSH từ một địa chỉ IPv4 `/32`. Private EC2 chỉ nhận SSH từ security group của bastion. [Mô hình và cách kiểm tra Lab 1](../Lab1/README.md)

| Phần | Mã nguồn | Luồng |
| --- | --- | --- |
| 1 | [Terraform](terraform/main.tf) và [GitHub Actions](../.github/workflows/lab2-terraform.yml) | Format, validate, Checkov, plan, apply |
| 2 | [CloudFormation pipeline](cloudformation/pipeline.yaml), [CodeBuild](cloudformation/buildspec.yaml) | CodeCommit → cfn-lint, đóng gói template, Taskcat → CloudFormation |
| 3 | [Jenkinsfile](Jenkinsfile) và [microservices](microservices/README.md) | Test, SonarQube, Docker build, push image, Kubernetes rollout |

Chạy các ví dụ dưới đây bằng PowerShell từ thư mục chứa `Lab1/` và `Lab2/`. Cần Terraform 1.10 trở lên, Python 3.11 cho các công cụ lint và AWS CLI v2 khi triển khai. [Cài Terraform](https://developer.hashicorp.com/terraform/install) · [Cài AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)

## 1. Terraform, GitHub Actions và Checkov

### Kiểm tra cục bộ

```powershell
terraform -chdir=Lab1/terraform fmt -check -recursive
terraform -chdir=Lab1/terraform init -backend=false
terraform -chdir=Lab1/terraform validate
terraform -chdir=Lab1/terraform test
python -m unittest discover -s Lab1/tests
terraform -chdir=Lab2/terraform fmt -check -recursive
terraform -chdir=Lab2/terraform init -backend=false
terraform -chdir=Lab2/terraform validate
python -m pip install 'checkov==3.4.14'
checkov --directory Lab2/terraform --framework terraform --skip-download
```

Checkov quét các module Terraform của Lab 1 qua các lời gọi module ở Lab 2. Ngoại lệ được ghi ngay cạnh tài nguyên liên quan. Cấu hình Terraform chọn AZ khả dụng theo account và region để chạy lab với cùng mã nguồn.

### Chạy trên GitHub khi sẵn sàng

Khi đưa mã lên repo GitHub riêng cho hai lab, đặt `Lab1/`, `Lab2/` và `.github/` ở gốc repo. [Workflow Lab 2](../.github/workflows/lab2-terraform.yml)

Pull request và push lên `main` có thay đổi Terraform hoặc script kiểm tra sẽ chạy `fmt`, `validate`, test Terraform và Python của Lab 1, cùng Checkov cho Lab 2. Bạn cũng có thể vào **Actions → Lab 2 Terraform → Run workflow** và chọn `validate` (mặc định) mà chưa cần cấu hình AWS.

### Bật plan và apply khi chuẩn bị triển khai AWS

1. Tạo trước bucket S3 lưu Terraform state, bật mã hóa và versioning. Workflow giữ state riêng tại `nt548/lab2/terraform.tfstate` và dùng S3 lockfile. [Terraform S3 backend và quyền cần thiết](https://developer.hashicorp.com/terraform/language/backend/s3)
2. Tạo GitHub environment `lab2-aws` với nhánh mặc định được phép deploy. Cấu hình IAM role dùng OIDC với audience `sts.amazonaws.com` và subject của repository. Subject thông thường là `repo:<OWNER>/<REPO>:environment:lab2-aws`. Với repository dùng immutable subject, dùng `repo:<OWNER>@<OWNER_ID>/<REPO>@<REPO_ID>:environment:lab2-aws`. Cấp role quyền quản lý VPC và EC2 trong region đã chọn, đọc AMI public SSM parameter, và truy cập bucket state cùng object lock tương ứng. [Cấu hình GitHub OIDC trên AWS](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws)
3. Điền các environment variables dưới đây. Chọn tên EC2 key pair đã tồn tại trong region và điền IP public `/32` của máy sẽ truy cập bastion.

| Variable | Giá trị ví dụ |
| --- | --- |
| `AWS_REGION` | `ap-southeast-1` |
| `AWS_ROLE_ARN` | `arn:aws:iam::123456789012:role/nt548-github-terraform` |
| `TF_STATE_BUCKET` | Tên bucket state của bạn |
| `TF_STATE_KEY` | `nt548/lab2/terraform.tfstate` (tùy chọn) |
| `EC2_KEY_NAME` | `nt548-key` |
| `SSH_CIDR` | `203.0.113.10/32`, thay bằng địa chỉ của bạn |

Vào **Actions → Lab 2 Terraform → Run workflow** trên nhánh mặc định. Chạy `plan` và xem log trước. Khi sẵn sàng, chọn `apply` để pipeline tạo và áp dụng kế hoạch mới.

Khi đã chạy apply, có thể kiểm tra route, gateway, security group và EC2 bằng script của Lab 1. Chép [backend.hcl.example](terraform/backend.hcl.example) thành `Lab2/terraform/backend.hcl`, điền đúng bucket, region và state key đã dùng trên GitHub, rồi chạy với AWS CLI đã đăng nhập.

```powershell
terraform -chdir=Lab2/terraform init -reconfigure -backend-config=backend.hcl
python Lab1/tests/verify.py --terraform-dir Lab2/terraform
```

## 2. CloudFormation, CodeCommit và CodePipeline

Kiểm tra tĩnh template trước khi tạo pipeline.

```powershell
python -m pip install 'cfn-lint==1.61.0'
$modules = (Get-ChildItem Lab1/cloudformation/modules/*.yaml).FullName
cfn-lint --regions ap-southeast-1 --template Lab2/cloudformation/pipeline.yaml Lab1/cloudformation/template.yaml @modules
```

Khi sẵn sàng chạy trên AWS, tạo một repository CodeCommit và push nhánh `main` có đủ `Lab1/` và `Lab2/`. Nếu nhánh lưu các bài trong thư mục `Lab/`, dùng `SourceLayout=parent-repo`. Repository, EC2 key pair, pipeline và AMI Amazon Linux 2023 x86_64 dùng cùng một AWS Region. Taskcat và bước triển khai dùng cùng tham số `AmiId`. Giữ ID này khi cập nhật pipeline. Tài khoản chạy lệnh bootstrap cần quyền tạo CloudFormation stack, IAM role và các tài nguyên pipeline. [Kết nối Git với CodeCommit](https://docs.aws.amazon.com/codecommit/latest/userguide/setting-up.html) · [Cách tìm AMI](../Lab1/README.md#cloudformation)

```powershell
$region = 'ap-southeast-1'
$repositoryName = 'nt548-labs'
$keyName = 'nt548-key'
$sshCidr = '203.0.113.10/32' # Thay bằng địa chỉ public IPv4 của bạn.
$amiId = 'ami-...' # Thay bằng ID Amazon Linux 2023 x86_64 đã chọn.
$sourceLayout = 'standalone'

aws cloudformation deploy `
  --region $region `
  --stack-name nt548-lab2-pipeline `
  --template-file Lab2/cloudformation/pipeline.yaml `
  --capabilities CAPABILITY_IAM `
  --parameter-overrides "CodeCommitRepository=$repositoryName" "KeyName=$keyName" "SshCidr=$sshCidr" "AmiId=$amiId" "SourceLayout=$sourceLayout"
```

Pipeline kiểm tra thay đổi ở nhánh nguồn. CodeBuild lint các template, đóng gói nested stacks vào S3 và dùng Taskcat tạo một stack kiểm thử tạm thời trong cùng region. Taskcat kiểm tra quá trình tạo stack rồi dọn tài nguyên kiểm thử. Khi build thành công, bước Deploy tạo hoặc cập nhật stack `nt548-lab2-pipeline-infra`, dùng CIDR của bạn. Báo cáo Taskcat nằm trong thư mục `taskcat/` của build artifact. Taskcat và stack triển khai dùng tài nguyên AWS thật, bao gồm EC2 và NAT Gateway. [Taskcat](https://aws-ia.github.io/taskcat/) · [CloudFormation deploy action](https://docs.aws.amazon.com/codepipeline/latest/userguide/action-reference-CloudFormation.html)

```powershell
aws codepipeline get-pipeline-state --name nt548-lab2-pipeline --region $region
python Lab1/tests/verify.py --stack-name nt548-lab2-pipeline-infra --region $region
```

Khi dọn lab, hủy tài nguyên Terraform bằng đúng backend và biến đã dùng. Với CloudFormation, dừng các lần chạy pipeline đang diễn ra, xóa stack `nt548-lab2-pipeline-infra` trước stack `nt548-lab2-pipeline` để CloudFormation vẫn dùng được service role và nested templates. Bucket artifact được giữ lại, có thể xóa sau khi đã xóa các phiên bản object bên trong.

## 3. Jenkins, SonarQube, Docker và Kubernetes

Chạy `npm test` trong `Lab2/microservices` để kiểm tra hai dịch vụ. Jenkins chạy test và phân tích SonarQube trước khi build Docker image. Bật `DEPLOY` để push image và triển khai vào Kubernetes sau khi đã cấu hình registry và cluster. [Thông số pipeline và cách kiểm tra dịch vụ](microservices/README.md)
