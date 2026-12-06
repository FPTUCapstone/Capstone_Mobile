class AppException implements Exception {
  const AppException([this.message = 'Đã xảy ra lỗi không mong muốn.']);

  final String message;

  @override
  String toString() => 'AppException: $message';
}

final class NetworkException extends AppException {
  const NetworkException([super.message = 'Vui lòng kiểm tra kết nối mạng.']);
}

final class ServerException extends AppException {
  const ServerException([
    super.message = 'Dịch vụ hiện đang tạm gián đoạn. Vui lòng thử lại sau.',
    this.code,
    this.statusCode,
  ]);

  final String? code;
  final int? statusCode;
}

final class AuthenticationException extends AppException {
  const AuthenticationException([
    super.message = 'Vui lòng đăng nhập để tiếp tục.',
  ]);
}

final class CacheException extends AppException {
  const CacheException([
    super.message = 'Không thể truy cập dữ liệu trên máy.',
  ]);
}
