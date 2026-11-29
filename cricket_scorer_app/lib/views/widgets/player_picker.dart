import 'package:flutter/material.dart';

import 'package:cricket_scorer_app/core/theme/pitch_theme.dart';

/// Shared Pitch Dynamic player dropdown with uppercase label, prefix icon,
/// and ellipsis truncation so long names never overflow on narrow screens.
class PlayerDropdownField extends StatelessWidget {
  final String label;
  final List<String> playerIds;
  final String? value;
  final String Function(String) nameOf;
  final void Function(String?) onChanged;
  final IconData? icon;

  const PlayerDropdownField({
    super.key,
    required this.label,
    required this.playerIds,
    required this.value,
    required this.nameOf,
    required this.onChanged,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            color: PitchTheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 5),
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(
            prefixIcon: Icon(
              icon ?? Icons.person_outline,
              size: 18,
              color: PitchTheme.primary,
            ),
            filled: true,
            fillColor: PitchTheme.surfaceContainerLow,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: PitchTheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: PitchTheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: PitchTheme.secondary,
                width: 1.5,
              ),
            ),
          ),
          items: playerIds
              .map(
                (id) => DropdownMenuItem(
                  value: id,
                  child: Text(
                    nameOf(id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// Shared modal player picker dialog. Returns the selected player ID or null.
Future<String?> showPlayerPickerDialog(
  BuildContext context, {
  required String title,
  required List<String> playerIds,
  required String Function(String) nameOf,
  String? currentId,
}) {
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: playerIds.length,
          itemBuilder: (c, i) {
            final id = playerIds[i];
            final isCurrent = currentId != null && id == currentId;
            return ListTile(
              title: Text(
                nameOf(id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              trailing: isCurrent
                  ? const Icon(Icons.check, color: PitchTheme.secondary)
                  : null,
              onTap: () => Navigator.pop(c, id),
            );
          },
        ),
      ),
    ),
  );
}
