Future<String?> readStoreString(String key) async => null;

Future<void> writeStoreString(String key, String value) async {}

Future<bool> localFileExists(String path) async => false;

Future<int> localFileLength(String path) async => 0;

Future<void> deleteLocalFile(String path) async {}

Future<String?> getDownloadDirectoryPath() async => null;

bool get isAndroidPlatform => false;
