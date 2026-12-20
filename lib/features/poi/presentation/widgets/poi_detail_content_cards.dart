import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_guide.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/pedestrian_zones.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_section_card.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a link outside the app (dialer, browser). Injectable for tests.
typedef PoiLinkLauncher = Future<bool> Function(Uri uri);

Future<bool> launchPoiLink(Uri uri) => launchUrl(
  uri,
  mode: uri.scheme == 'tel'
      ? LaunchMode.platformDefault
      : LaunchMode.externalApplication,
);

Future<void> _open(
  BuildContext context,
  PoiLinkLauncher launcher,
  Uri uri,
) async {
  var opened = false;
  try {
    opened = await launcher(uri);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Không mở được liên kết trên thiết bị.')),
    );
  }
}

class PoiVisitTipsCard extends StatelessWidget {
  const PoiVisitTipsCard({required this.tips, super.key});

  final String tips;

  @override
  Widget build(BuildContext context) {
    return PoiSectionCard(
      title: 'Mẹo tham quan',
      child: Text(
        tips,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(height: 1.55, color: PoiPalette.navy),
      ),
    );
  }
}

/// The sourced guide (highlights, prices, rules…), with its sources and the
/// date the content was checked.
class PoiGuideCard extends StatelessWidget {
  const PoiGuideCard({
    required this.guide,
    this.launchLink = launchPoiLink,
    super.key,
  });

  final PoiGuide guide;
  final PoiLinkLauncher launchLink;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final checked = guide.contentCheckedAtUtc;
    return PoiSectionCard(
      title: 'Thông tin tham quan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final section in guide.sections) ...[
            Text(
              section.heading,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: PoiPalette.teal,
              ),
            ),
            const SizedBox(height: 4),
            for (final line in section.lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(
                      child: Text(
                        line,
                        style: textTheme.bodyMedium?.copyWith(height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
          ],
          const Divider(height: 16),
          Text(
            'Nguồn',
            style: textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: PoiPalette.muted,
            ),
          ),
          for (final source in guide.sources)
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => _open(context, launchLink, Uri.parse(source.url)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    source.publisher,
                    style: textTheme.bodySmall?.copyWith(
                      color: PoiPalette.teal,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          if (checked != null)
            Text(
              'Kiểm tra ngày ${_vietnamDate(checked)}',
              style: textTheme.bodySmall?.copyWith(color: PoiPalette.muted),
            ),
        ],
      ),
    );
  }

  static String _vietnamDate(DateTime utc) {
    final date = utc.toUtc().add(const Duration(hours: 7));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year}';
  }
}

class PoiContactCard extends StatelessWidget {
  const PoiContactCard({
    this.phoneNumber,
    this.websiteUrl,
    this.launchLink = launchPoiLink,
    super.key,
  });

  final String? phoneNumber;
  final String? websiteUrl;
  final PoiLinkLauncher launchLink;

  @override
  Widget build(BuildContext context) {
    final phone = phoneNumber;
    final website = websiteUrl;
    final websiteUri = website == null ? null : Uri.tryParse(website);
    // Material ancestor inside the white card so the tiles' ink stays visible.
    return PoiSectionCard(
      title: 'Liên hệ',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            if (phone != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.call_outlined,
                  color: PoiPalette.teal,
                ),
                title: Text(phone),
                subtitle: const Text('Bấm để gọi'),
                onTap: () => _open(
                  context,
                  launchLink,
                  Uri(
                    scheme: 'tel',
                    path: phone.replaceAll(RegExp(r'[^\d+]'), ''),
                  ),
                ),
              ),
            if (websiteUri != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.language, color: PoiPalette.teal),
                title: Text(websiteUri.host),
                subtitle: const Text('Mở trang web'),
                onTap: () => _open(context, launchLink, websiteUri),
              ),
          ],
        ),
      ),
    );
  }
}

/// Walking-street hours for places in a zone such as the Hội An old town.
class PoiPedestrianZoneNotice extends StatelessWidget {
  const PoiPedestrianZoneNotice({required this.zone, this.now, super.key});

  final PedestrianZone zone;

  /// Defaults to the device clock.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final restricted = zone.isRestrictedAt(now ?? DateTime.now());
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: const Color(0xFF7A4A12),
      fontWeight: FontWeight.w600,
      height: 1.45,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.two_wheeler_outlined,
              size: 18,
              color: Color(0xFF7A4A12),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(zone.notice, style: style),
                  if (restricted)
                    Text(
                      'Đang trong giờ hạn chế xe.',
                      style: style?.copyWith(fontWeight: FontWeight.w800),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
