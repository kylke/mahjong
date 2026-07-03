import 'dart:io';

/// Returns the first non-loopback IPv4 address of this machine, or `null`
/// if none is found.
///
/// Used by [MdnsAdvertiser] and CLI host mode to advertise the correct LAN
/// IP so that other machines on the network can connect.
Future<String?> getLocalLanIp() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback && !addr.address.startsWith('169.254.')) {
          return addr.address;
        }
      }
    }
  } catch (_) {
    // No network interfaces available or no permission.
  }
  return null;
}
