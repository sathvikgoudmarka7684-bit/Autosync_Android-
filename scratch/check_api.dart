import 'package:local_auth/local_auth.dart';
import 'package:file_picker/file_picker.dart';

void main() async {
  // Let's check FilePicker
  final platform = FilePicker.platform;
  // Let's check LocalAuthentication authenticate signature
  final auth = LocalAuthentication();
  // Try checking older options or newer options
  // In older versions, authenticate had different parameters
}
