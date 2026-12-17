import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import 'controls.dart';
import 'layout.dart';

/// A name with one text button next to it.
class PersonRow extends StatelessWidget {
  const PersonRow({
    super.key,
    required this.person,
    required this.actionLabel,
    required this.onAction,
  });

  final Peer person;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LightCard(
        padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                person.name,
                style: voxText(20, weight: FontWeight.w600),
              ),
            ),
            VoxTextButton(
              label: actionLabel,
              color: VoxColors.blueText,
              onTap: onAction,
            ),
          ],
        ),
      ),
    );
  }
}
