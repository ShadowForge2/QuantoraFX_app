import 'dart:io' as io;
String get platformOperatingSystem => io.Platform.operatingSystem;
String get platformOperatingSystemVersion => io.Platform.operatingSystemVersion;
String get platformLocalHostname => io.Platform.localHostname;
int get platformNumberOfProcessors => io.Platform.numberOfProcessors;
