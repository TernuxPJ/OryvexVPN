import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/maintenance_service.dart';
import '../core/text_direction_util.dart';
import 'theme.dart';

/// Full-screen blocking maintenance view shown whenever `/maintenance/maintenance.txt` has `status: on`.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({
    super.key,
    required this.state,
    required this.checking,
    required this.onCheckAgain,
  });

  final MaintenanceState state;
  final bool checking;
  final VoidCallback onCheckAgain;

  @override
  Widget build(BuildContext context) {
    final rtl = isRtlText('${state.title} ${state.message}');
    final dir = rtl ? TextDirection.rtl : TextDirection.ltr;

    return Directionality(
      textDirection: dir,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
              decoration: BoxDecoration(
                color: Ox.card,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Ox.warn.withValues(alpha: Ox.darkMode ? 0.30 : 0.28)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MaintenanceIcon(state: state),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Ox.warn.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      rtl ? 'در حال تعمیر' : 'Maintenance',
                      style: Ox.body(11.5, weight: FontWeight.w600, color: Ox.warn),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    state.title,
                    textAlign: TextAlign.center,
                    textDirection: textDirectionFor(state.title),
                    style: Ox.headline(22, color: Ox.text),
                  ),
                  if (state.message.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      state.message,
                      textAlign: TextAlign.center,
                      textDirection: textDirectionFor(state.message),
                      style: Ox.body(14.5, color: Ox.secondary),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: checking ? null : onCheckAgain,
                    icon: checking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      checking
                          ? (rtl ? 'در حال بررسی…' : 'Checking…')
                          : (rtl ? 'بررسی مجدد' : 'Check again'),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Ox.blueCta,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MaintenanceIcon extends StatelessWidget {
  const _MaintenanceIcon({required this.state});

  final MaintenanceState state;

  @override
  Widget build(BuildContext context) {
    if (state.svgIcon != null) {
      return SvgPicture.string(
        state.svgIcon!,
        width: 64,
        height: 64,
        fit: BoxFit.contain,
      );
    }
    if (state.pngIcon != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Image.memory(
          state.pngIcon!,
          width: 64,
          height: 64,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: Ox.warn.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Ox.warn.withValues(alpha: 0.35)),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.build_rounded, size: 30, color: Ox.warn),
    );
  }
}
