import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderImage;

import '../motion/pressable.dart';
import '../motion/rounded_hero.dart';
import '../profile/avatar_viewer.dart';

/// The photo at the top of a person's page, clipped to [borderRadius]: a
/// tap opens it large and whole (see [showAvatarViewer]), growing out of
/// the page's crop of it.
class ViewablePhoto extends StatefulWidget {
  const ViewablePhoto({
    super.key,
    required this.url,
    required this.label,
    required this.borderRadius,
    required this.child,
    this.heroTag,
    this.pressedScale = 0.96,
  });

  /// Nothing opens without one.
  final String? url;

  /// Who is in the photo, for screen readers.
  final String label;
  final BorderRadius borderRadius;

  /// Tag of the photo that was tapped to open the page (see
  /// `personHeroTag`), so it flies here.
  final String? heroTag;

  /// See [Pressable.pressedScale]; 1 for a photo that runs edge to edge.
  final double pressedScale;

  /// The photo, sized by the parent.
  final Widget child;

  @override
  State<ViewablePhoto> createState() => _ViewablePhotoState();
}

class _ViewablePhotoState extends State<ViewablePhoto> {
  /// Flies the photo into the viewer when the page was not opened from one.
  final _viewerTag = Object();

  /// The shape of nearly every photo on AniList, until this one has loaded.
  static const _usualAspectRatio = 2 / 3;

  /// The whole photo's shape, read off the image the page is showing: the
  /// page crops it.
  double get _aspectRatio {
    RenderImage? found;
    void visit(RenderObject object) {
      if (found != null) return;
      if (object is RenderImage && object.image != null) {
        found = object;
      } else {
        object.visitChildren(visit);
      }
    }

    context.findRenderObject()?.visitChildren(visit);
    final image = found?.image;
    return image == null ? _usualAspectRatio : image.width / image.height;
  }

  void _open() {
    final url = widget.url;
    if (url == null || url.isEmpty) return;
    showAvatarViewer(context, url: url, heroTag: widget.heroTag ?? _viewerTag, aspectRatio: _aspectRatio);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: widget.url?.isNotEmpty == true,
        image: true,
        label: widget.label,
        // Always tappable, doing nothing without a photo yet: adding the
        // gesture later would rebuild the hero mid-flight.
        child: Pressable(
          onTap: _open,
          pressedScale: widget.pressedScale,
          child: RoundedHero(
            tag: widget.heroTag ?? _viewerTag,
            borderRadius: widget.borderRadius,
            child: widget.child,
          ),
        ),
      );
}
