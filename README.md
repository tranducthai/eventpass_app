# EventPass — app người mua và nhà tổ chức (Flutter)

App Android/iOS dùng chung backend với website EventPass (`booking-ticket-system`, nhánh `develop`, commit `583dbed`).
Người mua và nhà tổ chức dùng chung app này; đăng nhập bằng tài khoản nào thì vào khu vực của tài khoản đó.
App soát vé là repo riêng: `eventpass_checker`. Trang quản trị (admin) không có trong app.

## Chạy thử

Cần Flutter bản stable 3.38 trở lên.

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Mặc định app gọi **server thật** tại `https://eventpass.ap.vn`. Muốn dùng backend trên máy bạn:

```bash
flutter run --dart-define-from-file=env/local.json
```

`env/local.json` dùng `10.0.2.2` (máy ảo Android). iOS Simulator thì đổi thành `localhost`; điện thoại thật thì đổi thành IP LAN của máy tính.

| Biến | Ý nghĩa | Mặc định |
| --- | --- | --- |
| `DOMAIN` | Tên miền, dùng để suy ra các địa chỉ bên dưới | `eventpass.ap.vn` |
| `API_BASE_URL` | api-gateway | `https://DOMAIN/api` |
| `NOTIFICATION_WS_URL` | Socket thông báo | `https://ws-notify.DOMAIN` |
| `EVENT_WS_URL` | Socket trạng thái ghế | `https://ws-event.DOMAIN` |
| `CUSTOMER_URL` | Website người mua (link chia sẻ, trang quay về sau thanh toán) | `https://DOMAIN` |
| `GOOGLE_LOGIN` | Hiện nút đăng nhập Google | `false` |

## Cấu trúc

```
lib/app.dart        đường dẫn màn hình (trùng với đường dẫn trên web)
lib/core/           gọi API, phiên đăng nhập, cache dữ liệu, đa ngôn ngữ, kiểm tra form, socket
lib/widgets/        thành phần giao diện dùng chung
lib/auth/           đăng nhập, đăng ký, quên mật khẩu, xác nhận email
lib/customer/       khu vực người mua
lib/organizer/      khu vực nhà tổ chức
assets/i18n/        bản dịch của web (en, zh, ja, ko) + app.json cho chữ chỉ có trong app
assets/editor.html  trình soạn thảo phần giới thiệu sự kiện
```

## Đăng nhập Google

Nút này đang **ẩn**, vì backend chỉ trả kết quả đăng nhập về `FRONTEND_URL` hoặc `ORGANIZATION_URL` (website).
App đã viết sẵn phần của mình: mở `/user/auth/google?return_to=eventpass://oauth` và chờ `eventpass://oauth?code=…` (hoặc `?loi=…`),
rồi đổi mã tại `POST /user/auth/oauth/exchange`.

Để bật: cho `oauth.controller.ts` của user-service chấp nhận `return_to=eventpass://oauth`, sau đó build với `--dart-define=GOOGLE_LOGIN=true`.
Trong lúc chờ, người chỉ có tài khoản Google vẫn vào được app bằng cách đặt mật khẩu qua "Quên mật khẩu".

## Mở link của website bằng app

Android đã khai báo `eventpass.ap.vn` và `org.eventpass.ap.vn`. Để link trong email mở thẳng app, website phải phục vụ
`/.well-known/assetlinks.json` chứa tên gói `vn.ap.eventpass` và SHA-256 của khóa ký.
iOS cần thêm Associated Domains (`applinks:eventpass.ap.vn`) trong Xcode và file `/.well-known/apple-app-site-association`.
Chưa có các file này thì link vẫn mở bằng trình duyệt như bình thường.

## Phát hành

Android: tạo khóa ký rồi ghi `android/key.properties` (đã nằm trong `.gitignore`):

```
storeFile=/duong/dan/upload.jks
storePassword=...
keyAlias=...
keyPassword=...
```

```bash
flutter build appbundle
flutter build ipa       # cần macOS, Xcode và tài khoản Apple Developer
```

Mã app là `vn.ap.eventpass`. Muốn đổi thì đổi **trước** lần đưa lên cửa hàng đầu tiên.
