import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import 'controls.dart';

/// Where the Terms of Use and the Privacy Policy are published (site/ in the
/// repository, put online by the "Website" workflow).
const legalSite = 'https://akikto.github.io/VOXORA';
final termsUrl = Uri.parse('$legalSite/terms/');
final privacyUrl = Uri.parse('$legalSite/privacy/');

/// The two links side by side, opened in the phone's browser.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        VoxTextButton(
          label: l10n.termsOfUse,
          color: color,
          onTap: () => _open(termsUrl),
        ),
        VoxTextButton(
          label: l10n.privacyPolicy,
          color: color,
          onTap: () => _open(privacyUrl),
        ),
      ],
    );
  }

  static Future<void> _open(Uri url) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Exception {
      // No browser on the phone: nothing more can be done here.
    }
  }
}
