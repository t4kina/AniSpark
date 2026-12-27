import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../screens/user_profile_screen.dart';
import '../../theme/app_motion.dart';
import '../../utils/translations.dart' show tr;
import '../app_sheet.dart';
import '../dev_badge.dart';
import '../load_error_view.dart';
import '../motion/arrival_builder.dart';
import '../sheet_list_surface.dart';
import '../skeletons.dart';
import '../state_message.dart';

/// Lists the people someone follows or is followed by; a tap on one opens
/// their profile.
///
/// The people are [preloaded] or else come from [load]. [expected] is how
/// many there should be, so the sheet can open at that height while they
/// load, and an empty answer is not taken for nobody.
Future<void> showFollowSheet(
  BuildContext context, {
  required String title,
  required Future<List<dynamic>> Function() load,
  List<dynamic>? preloaded,
  int expected = 0,
}) =>
    showAppSheet<void>(
      context: context,
      maxHeightFraction: _maxHeightFraction,
      builder: (_) => _FollowSheet(title: title, load: load, preloaded: preloaded, expected: expected),
    );

/// The most of the screen the sheet takes; past it the list scrolls.
const _maxHeightFraction = 0.7;

class _FollowSheet extends StatefulWidget {
  const _FollowSheet({required this.title, required this.load, this.preloaded, this.expected = 0});

  final String title;
  final Future<List<dynamic>> Function() load;
  final List<dynamic>? preloaded;
  final int expected;

  @override
  State<_FollowSheet> createState() => _FollowSheetState();
}

class _FollowSheetState extends State<_FollowSheet> {
  static const _listBottomPadding = 24.0;

  /// Rows the placeholder shows when nobody is expected: about what "nobody
  /// here" takes, so the sheet barely moves between the two.
  static const _fewRows = 3;

  /// More placeholder rows than this never fit under the sheet's height.
  static const _manyRows = 12;

  late List<dynamic>? _users = widget.preloaded;
  bool _loading = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    if (widget.preloaded == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _hasError = false;
    });
    try {
      final people = await widget.load();
      if (!mounted) return;
      setState(() {
        _users = people;
        _loading = false;
        // An answer AniList refused comes back empty.
        _hasError = people.isEmpty && widget.expected > 0;
      });
    } on Exception catch (e) {
      debugPrint('[FollowSheet] Loading the people failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasError = true;
      });
    }
  }

  /// Like the other pickers (the Sort sheet): as tall as its people, up to
  /// [_maxHeightFraction] of the screen, and a drag scrolls the list
  /// inside it rather than raising the whole sheet.
  @override
  Widget build(BuildContext context) {
    // What loads while the sheet is still sliding up waits for it to
    // arrive: changing height mid-slide shows as a step in the animation.
    return ArrivalBuilder(builder: (context, arrived) => _buildSheet(context, arrived: arrived));
  }

  Widget _buildSheet(BuildContext context, {required bool arrived}) {
    final lang = context.watch<SettingsProvider>().language;
    final Widget body;
    if (_loading || (!arrived && widget.preloaded == null)) {
      // A row per person on the way, so the sheet opens as tall as it will
      // be and the list replaces the placeholder without moving it.
      body = Flexible(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: _listBottomPadding),
          child: PeopleSkeleton(
            rows: widget.expected > 0 ? math.min(widget.expected, _manyRows) : _fewRows,
            avatarSize: 44,
            // As tall as a row of the list, the avatar where it will be.
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          ),
        ),
      );
    } else if (_hasError) {
      body = LoadErrorView(onRetry: _load);
    } else if (_users == null || _users!.isEmpty) {
      body = StateMessage(icon: Icons.people_outline_rounded, message: tr('profile_nobody_here', lang));
    } else {
      body = Flexible(
        child: SheetListSurface(
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, _listBottomPadding),
            itemCount: _users!.length,
            itemBuilder: (_, i) => _UserTile(user: _users![i]),
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: AnimatedSize(
        duration: AppMotion.of(context, AppMotion.short),
        curve: AppMotion.standard,
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(widget.title),
            body,
          ],
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  final dynamic user;
  const _UserTile({required this.user});

  @override
  Widget build(BuildContext context) {
    final u = user as Map<String, dynamic>;
    final id = u['id'] as int?;
    final name = u['name'] as String? ?? '';
    final avatar = u['avatar']?['large'] as String?;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage: avatar != null ? CachedNetworkImageProvider(avatar) : null,
        child: avatar == null ? const Icon(Icons.person, size: 22) : null,
      ),
      title: BadgedName(name, style: const TextStyle(fontWeight: FontWeight.w500)),
      onTap: id != null
          ? () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => UserProfileScreen(
                    userId: id, name: name, avatarUrl: avatar)))
          : null,
    );
  }
}
