import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/more_bridge.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';

enum PhoneTab { favourites, recents, contacts, keypad }

/// Big-button phone: favourite contacts, recent calls, contacts and a
/// keypad. Calls go through the unit's own dialer (Bluetooth phone on
/// most head units).
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  PhoneTab _tab = AppSettings.instance.phoneFavourites.isEmpty
      ? PhoneTab.recents
      : PhoneTab.favourites;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'Phone',
                    style: t.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 24),
                  Flexible(
                    child: SegmentedButton<PhoneTab>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: PhoneTab.favourites,
                          icon: Icon(Icons.star_rounded),
                          label: Text('Favourites'),
                        ),
                        ButtonSegment(
                          value: PhoneTab.recents,
                          icon: Icon(Icons.history_rounded),
                          label: Text('Recents'),
                        ),
                        ButtonSegment(
                          value: PhoneTab.contacts,
                          icon: Icon(Icons.person_rounded),
                          label: Text('Contacts'),
                        ),
                        ButtonSegment(
                          value: PhoneTab.keypad,
                          icon: Icon(Icons.dialpad_rounded),
                          label: Text('Keypad'),
                        ),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (v) => setState(() => _tab = v.first),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: switch (_tab) {
                  PhoneTab.favourites => _Favourites(
                    onAdd: () => setState(() => _tab = PhoneTab.contacts),
                  ),
                  PhoneTab.recents => const _Recents(),
                  PhoneTab.contacts => const _Contacts(),
                  PhoneTab.keypad => const _Keypad(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _call(BuildContext context, String number, [String? name]) async {
  final ok = await More.call(number);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Couldn\'t call ${name ?? number}: no phone app found'),
      ),
    );
  }
}

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '#';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
      .toUpperCase();
}

Color _avatarColor(String name) {
  const colors = [
    Color(0xFF2F7BFF),
    Color(0xFF2ECC71),
    Color(0xFFFF7A1A),
    Color(0xFF9C5CFF),
    Color(0xFFE53935),
    Color(0xFF00BCD4),
    Color(0xFFFF4F9A),
    Color(0xFFFFB300),
  ];
  return colors[name.hashCode.abs() % colors.length];
}

class _Favourites extends StatelessWidget {
  const _Favourites({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final favs = s.phoneFavourites;
        return GridView.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 1.15,
          ),
          itemCount: favs.length + 1,
          itemBuilder: (context, i) {
            if (i == favs.length) {
              return DashCard(
                onTap: onAdd,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 44,
                        color: accent,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Add favourite',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Text('Tap the star on a contact'),
                    ],
                  ),
                ),
              );
            }
            final f = favs[i];
            final name = f['name'] ?? f['number'] ?? '';
            return GestureDetector(
              onLongPress: () async {
                final remove = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text('Remove $name from favourites?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                );
                if (remove == true) {
                  s.phoneFavourites = [...favs]..removeAt(i);
                }
              },
              child: DashCard(
                onTap: () => _call(context, f['number']!, name),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: _avatarColor(name),
                      child: Text(
                        _initials(name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      f['number'] ?? '',
                      maxLines: 1,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Recents extends StatefulWidget {
  const _Recents();

  @override
  State<_Recents> createState() => _RecentsState();
}

class _RecentsState extends State<_Recents> {
  List<RecentCall>? _calls;
  bool _denied = false;

  @override
  void initState() {
    super.initState();
    More.callLog().then((c) {
      if (!mounted) return;
      setState(() {
        _calls = c ?? [];
        _denied = c == null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final calls = _calls;
    if (calls == null) return const Center(child: CircularProgressIndicator());
    if (calls.isEmpty) {
      return _Empty(
        _denied
            ? 'Allow call history to see recent calls here.'
            : 'No recent calls. On most head units they appear once the phone '
                  'is connected over Bluetooth.',
        action: _denied
            ? (
                'Open app settings',
                () => NativeBridge.appInfo('lk.codezync.car_launcher'),
              )
            : null,
      );
    }
    return DashCard(
      padding: 8,
      child: ListView.separated(
        itemCount: calls.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final c = calls[i];
          final name = (c.name == null || c.name!.isEmpty) ? c.number : c.name!;
          return ListTile(
            minVerticalPadding: 14,
            leading: Icon(
              switch (c.type) {
                2 => Icons.call_made_rounded,
                3 || 5 => Icons.call_missed_rounded,
                _ => Icons.call_received_rounded,
              },
              color: c.missed ? alertRed : accent,
              size: 28,
            ),
            title: Text(
              name,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: c.missed ? alertRed : null,
              ),
            ),
            subtitle: Text(DateFormat('EEE d MMM, h:mm a').format(c.date)),
            trailing: IconButton.filled(
              iconSize: 28,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFF2ECC71),
              ),
              icon: const Icon(Icons.call_rounded, color: Colors.white),
              onPressed: () => _call(context, c.number, name),
            ),
            onTap: () => _call(context, c.number, name),
          );
        },
      ),
    );
  }
}

class _Contacts extends StatefulWidget {
  const _Contacts();

  @override
  State<_Contacts> createState() => _ContactsState();
}

class _ContactsState extends State<_Contacts> {
  List<Contact>? _all;
  bool _denied = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    More.contacts().then((c) {
      if (!mounted) return;
      setState(() {
        _all = c ?? [];
        _denied = c == null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) return const Center(child: CircularProgressIndicator());
    if (all.isEmpty) {
      return _Empty(
        _denied
            ? 'Allow contacts to call people by name.'
            : 'No contacts yet. Most head units copy them from the phone once '
                  'it is connected over Bluetooth.',
        action: _denied
            ? (
                'Open app settings',
                () => NativeBridge.appInfo('lk.codezync.car_launcher'),
              )
            : null,
      );
    }
    final s = AppSettings.instance;
    final q = _q.toLowerCase();
    final list = q.isEmpty
        ? all
        : all
              .where(
                (c) => c.name.toLowerCase().contains(q) || c.number.contains(q),
              )
              .toList();
    return Column(
      children: [
        TextField(
          style: const TextStyle(fontSize: 20),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Search ${all.length} contacts',
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(40),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (v) => setState(() => _q = v),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: DashCard(
            padding: 8,
            child: ListenableBuilder(
              listenable: s,
              builder: (context, _) {
                final favNumbers = {
                  for (final f in s.phoneFavourites) f['number'],
                };
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final c = list[i];
                    final fav = favNumbers.contains(c.number);
                    return ListTile(
                      minVerticalPadding: 12,
                      leading: CircleAvatar(
                        backgroundColor: _avatarColor(c.name),
                        child: Text(
                          _initials(c.name),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(
                        c.name,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(c.number),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            iconSize: 30,
                            tooltip: fav
                                ? 'Remove from favourites'
                                : 'Add to favourites',
                            icon: Icon(
                              fav
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              color: fav ? const Color(0xFFFFB300) : null,
                            ),
                            onPressed: () {
                              final favs = [...s.phoneFavourites];
                              if (fav) {
                                favs.removeWhere(
                                  (f) => f['number'] == c.number,
                                );
                              } else {
                                favs.add(c.toMap());
                              }
                              s.phoneFavourites = favs;
                            },
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            iconSize: 28,
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFF2ECC71),
                            ),
                            icon: const Icon(
                              Icons.call_rounded,
                              color: Colors.white,
                            ),
                            onPressed: () => _call(context, c.number, c.name),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Keypad extends StatefulWidget {
  const _Keypad();

  @override
  State<_Keypad> createState() => _KeypadState();
}

class _KeypadState extends State<_Keypad> {
  String _number = '';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'];
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                child: Text(
                  _number.isEmpty ? 'Enter a number' : _number,
                  style: t.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: _number.isEmpty
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    iconSize: 34,
                    style: IconButton.styleFrom(fixedSize: const Size(76, 76)),
                    icon: const Icon(Icons.backspace_outlined),
                    onPressed: _number.isEmpty
                        ? null
                        : () => setState(
                            () => _number = _number.substring(
                              0,
                              _number.length - 1,
                            ),
                          ),
                  ),
                  const SizedBox(width: 24),
                  IconButton.filled(
                    iconSize: 40,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(96, 96),
                      backgroundColor: const Color(0xFF2ECC71),
                    ),
                    icon: const Icon(Icons.call_rounded, color: Colors.white),
                    onPressed: _number.isEmpty
                        ? null
                        : () => _call(context, _number),
                  ),
                ],
              ),
            ],
          ),
        ),
        AspectRatio(
          aspectRatio: 3 / 4,
          child: GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final k in keys)
                DashCard(
                  padding: 0,
                  onTap: () => setState(() => _number += k),
                  child: Center(
                    child: Text(
                      k,
                      style: t.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text, {this.action});

  final String text;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (action != null) ...[
          const SizedBox(height: 14),
          FilledButton(onPressed: action!.$2, child: Text(action!.$1)),
        ],
      ],
    ),
  );
}
