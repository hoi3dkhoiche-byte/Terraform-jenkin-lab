# Microservices với Jenkins

Ứng dụng mẫu gồm hai dịch vụ HTTP viết bằng Node.js. `products` cung cấp danh sách và chi tiết sản phẩm. `orders` gọi `products` qua HTTP để bổ sung thông tin sản phẩm vào đơn hàng mẫu. Dữ liệu được khai báo trong mã nguồn.

| Dịch vụ | API |
| --- | --- |
| `products` | `GET /healthz`, `GET /products`, `GET /products/101` |
| `orders` | `GET /healthz`, `GET /orders/1` |

## Chạy và kiểm thử cục bộ

Mở thư mục `Lab2/microservices` trong thư mục lab và dùng Node.js 24 cùng npm.

```sh
npm test
```

Lệnh trên chạy kiểm thử HTTP cho cả hai dịch vụ, bao gồm trường hợp dịch vụ sản phẩm báo lỗi, và ghi độ phủ mã nguồn vào `coverage/lcov.info`.

Để dùng thử API, chạy `node products/server.js` và `node orders/server.js` trong hai terminal. Sau đó gọi các địa chỉ sau. Trên PowerShell có thể dùng `curl.exe`.

```sh
curl http://localhost:8080/products
curl http://localhost:8081/orders/1
```

Đơn `1` trả về sản phẩm `101` (`Keyboard`) và số lượng `2`. Khi `products` dừng, `GET /orders/1` trả HTTP `502`.

Build hai image bằng Docker khi Docker Engine đang chạy.

```sh
docker build -t lab2-products:local products
docker build -t lab2-orders:local orders
```

## Cấu hình Jenkins và SonarQube

1. Cài các plugin Pipeline, Git, Credentials Binding, Docker Pipeline và SonarQube Scanner for Jenkins. Chuẩn bị agent Linux mang nhãn `lab2-linux`, có `git`, Bash, Node.js 24, npm, `sonar-scanner`, quyền dùng Docker Engine và `kubectl` để triển khai.
2. Tạo project SonarQube với key `nt548-lab2-microservices`. Lưu token phân tích dưới dạng Jenkins **Secret text** và chọn credential đó trong cấu hình SonarQube server của Jenkins, đặt tên server là `lab2-sonarqube`.
3. Tạo webhook trong SonarQube trỏ đến `https://<jenkins-host>/sonarqube-webhook/`. SonarQube cần truy cập được URL Jenkins này để quality gate trả kết quả. [Tài liệu SonarQube](https://docs.sonarsource.com/sonarqube-server/2026.1/analyzing-source-code/ci-integration/jenkins-integration/pipeline-pause)
4. Tạo job kiểu **Pipeline script from SCM**, chọn Git, nhập URL và nhánh của repository, rồi đặt **Script Path** là `Lab2/Jenkinsfile` nếu `Lab/` là gốc repository hoặc `Lab/Lab2/Jenkinsfile` nếu dùng repository cha. Jenkins tự tìm thư mục ứng dụng theo cấu trúc checkout.
5. Chạy job với `DEPLOY=false` để chạy test, tải kết quả phân tích và LCOV lên SonarQube, chờ quality gate và build hai Docker image.

## Triển khai lên Kubernetes

1. Chuẩn bị namespace `lab2` hoặc namespace bạn sẽ nhập ở bước chạy job. Lưu kubeconfig của cụm đích vào Jenkins dưới dạng **Secret file** có ID `lab2-kubeconfig`. Tài khoản trong kubeconfig cần quyền `get`, `create`, `patch` cho Deployment và Service, cùng quyền `list`, `watch` cho Deployment trong namespace.
2. Tạo hai Docker Hub repository `lab2-products` và `lab2-orders` trong cùng namespace Docker Hub. Lưu tên đăng nhập và access token có quyền push vào Jenkins dưới dạng **Username with password** có ID `lab2-dockerhub`. Nếu ảnh là private, cấu hình image pull secret cho service account mặc định của namespace Kubernetes.
3. Chạy **Build with Parameters** với `DEPLOY=true`, nhập `DOCKERHUB_NAMESPACE` và kiểm tra `K8S_NAMESPACE`. Jenkins push hai image mang tag theo Git commit và số build, thay image trong manifest Kubernetes, rồi chờ hai Deployment sẵn sàng.

Kiểm tra Pod, Service và API từ máy có quyền truy cập cụm. Thay `lab2` nếu dùng namespace khác.

```sh
kubectl -n lab2 get deployments,pods,services
kubectl -n lab2 port-forward service/orders 8081:8080
```

Giữ lệnh port-forward chạy và gọi API ở terminal khác.

```sh
curl http://localhost:8081/healthz
curl http://localhost:8081/orders/1
```

`GET /healthz` trả HTTP `200`, còn `GET /orders/1` trả về đơn hàng kèm sản phẩm. Kết quả thứ hai kiểm tra cả đường kết nối qua Service `products` trong Kubernetes.
