import 'dart:io';

/// Checks real OS network reachability on mobile and desktop platforms so
/// turning on Airplane Mode or disabling Wi-Fi/mobile data causes the stub
/// endpoint to behave as offline.
Future<bool> checkDeviceConnectivity() async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
    );
    final hasRoutableAddress = interfaces.any(
      (iface) => iface.addresses.any(
        (address) => !address.isLoopback && !address.isLinkLocal,
      ),
    );
    if (!hasRoutableAddress) {
      return false;
    }

    final lookup = await InternetAddress.lookup(
      'example.com',
    ).timeout(const Duration(seconds: 2));
    return lookup.isNotEmpty && lookup.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
