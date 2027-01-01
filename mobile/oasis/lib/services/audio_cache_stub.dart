bool get supportsWebAudioCache => false;

Future<bool> cacheAudioUrl(String url) async => false;

Future<bool> isAudioCached(String url) async => false;

Future<bool> removeCachedAudio(String url) async => false;

Future<int> countCachedAudio() async => 0;

Future<void> clearCachedAudio() async {}
