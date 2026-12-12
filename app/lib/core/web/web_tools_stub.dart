void download(String name, String text, String mime) {}
Future<String> share(String title, String text) async => 'failed';
void printHtml(String html) {}
void fullscreen(bool on) {}
bool sessionFlag(bool set) => true;
Future<bool> bioAvailable() async => false;
Future<String> bioRegister(String userId, String name) async => 'error:unsupported';
Future<String> bioVerify(String credentialId) async => 'error:unsupported';
Future<String> bioSeal(String credentialId, String text) async => 'error:unsupported';
Future<String> bioOpen(String credentialId, String sealed) async => 'error:unsupported';
void downloadUrl(String name, String dataUrl) {}
Future<String> shareFile(String name, String dataUrl, String text) async => 'failed';
void primeAudio() {}
Future<String> makeVideo(String json) async => 'error:unsupported';
Future<String> pickFile(String accept) async => 'error:unsupported';
