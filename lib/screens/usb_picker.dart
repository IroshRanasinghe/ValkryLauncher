import 'package:flutter/material.dart';

import '../services/sense_bridge.dart';
import '../widgets/dash_card.dart';

/// Lists the plugged-in USB serial devices to choose from.
Future<UsbDevice?> pickUsbDevice(BuildContext context, String what) async {
  final devices = await Sense.usbDevices();
  if (!context.mounted) return null;
  return showDialog<UsbDevice>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('USB devices'),
      content: SizedBox(
        width: 460,
        child: devices.isEmpty
            ? Text(
                'Nothing suitable is plugged in. Connect the $what to a USB '
                'port of the head unit and try again. If it still isn\'t '
                'listed, it doesn\'t use a serial chip the launcher knows.',
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final u in devices)
                    ListTile(
                      leading: Icon(Icons.usb_rounded, color: accent),
                      title: Text(u.name),
                      subtitle: Text('${u.chip} · ${u.address}'),
                      onTap: () => Navigator.pop(d, u),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}
