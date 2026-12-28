import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';

/// Single-screen hero upload & sync overlay inspired by Plushify's clean launch UX.
/// Floats directly over the live Editorial Atlas world map and includes a compact,
/// native 60fps 3-step cropped visual export guide right inside the upload card.
class UploadSyncOverlay extends StatelessWidget {
  final TimelineState state;
  final AtlasPalette palette;
  final VoidCallback onPickFile;
  final VoidCallback onLoadDemo;
  final VoidCallback onShowExportGuide;

  const UploadSyncOverlay({
    super.key,
    required this.state,
    required this.palette,
    required this.onPickFile,
    required this.onLoadDemo,
    required this.onShowExportGuide,
  });

  @override
  Widget build(BuildContext context) {
    final isSyncing = state.status == TimelineLoadStatus.syncing;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            palette.chromeBg.withValues(alpha: 0.82),
            palette.chromeBg.withValues(alpha: 0.60),
            palette.chromeBg.withValues(alpha: 0.90),
          ],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: palette.chromeBg.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: palette.accentGold.withValues(alpha: 0.25),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: isSyncing
                    ? _buildSyncingBody()
                    : _buildUploadBody(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSyncingBody() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        SizedBox(
          width: 56,
          height: 56,
          child: CircularProgressIndicator(
            strokeWidth: 3.5,
            valueColor: AlwaysStoppedAnimation(palette.accentGold),
            backgroundColor: palette.progressTrack,
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'Syncing Your Journey',
          style: TextStyle(
            color: palette.chromeTextPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          state.syncMessage.isNotEmpty
              ? state.syncMessage
              : 'Analyzing coordinates & unlocking territories…',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.chromeTextSecondary,
            fontSize: 14,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 14),
        _PrivacyBadge(palette: palette),
      ],
    );
  }

  Widget _buildUploadBody(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brand badge (RoamLine app emblem)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: palette.accentGold.withValues(alpha: 0.55),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14.5),
                child: Image.asset(
                  'assets/icon/app_icon.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.explore_rounded,
                    color: palette.accentGold,
                    size: 28,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          AppConstants.appName,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.chromeTextPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Google Maps Timeline Visualizer',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.accentGold,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 14),

        // Inline 3-step cropped PNG visual guide (native 60fps crossfade, zero GIF lag!)
        _InlineExportStepCard(palette: palette),

        if (state.status == TimelineLoadStatus.error &&
            state.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: palette.coralFlight.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: palette.coralFlight.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              state.errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.coralFlight,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],

        const SizedBox(height: 16),

        // Primary CTA: Upload & Sync Timeline JSON
        FilledButton.icon(
          onPressed: state.geoReady ? onPickFile : null,
          icon: const Icon(Icons.upload_file_rounded, size: 20),
          label: const Text('Upload Timeline JSON / ZIP'),
          style: FilledButton.styleFrom(
            backgroundColor: palette.accentGold,
            foregroundColor: palette.chromeBg,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),

        const SizedBox(height: 9),

        // Secondary CTA: Instant Demo Preview
        OutlinedButton.icon(
          onPressed: state.geoReady ? onLoadDemo : null,
          icon: Icon(
            Icons.play_circle_outline_rounded,
            size: 20,
            color: palette.chromeTextPrimary,
          ),
          label: Text(
            'Try 2026 Demo Journey',
            style: TextStyle(
              color: palette.chromeTextPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            side: BorderSide(
              color: Colors.white.withValues(alpha: 0.2),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Compact link for Android & Google Takeout instructions
        TextButton.icon(
          onPressed: onShowExportGuide,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
          ),
          icon: Icon(
            Icons.help_outline_rounded,
            size: 15,
            color: palette.chromeTextSecondary,
          ),
          label: Text(
            'Android & Google Takeout instructions',
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: 4),
        _PrivacyBadge(palette: palette),
      ],
    );
  }
}

/// Compact inline 3-step cropped PNG switcher right inside the upload card.
/// Uses native 60fps AnimatedSwitcher over lightweight static PNG strips (no GIF overhead).
class _InlineExportStepCard extends StatefulWidget {
  final AtlasPalette palette;

  const _InlineExportStepCard({required this.palette});

  @override
  State<_InlineExportStepCard> createState() => _InlineExportStepCardState();
}

class _InlineExportStepCardState extends State<_InlineExportStepCard> {
  static const _steps = [
    (
      tab: '1. Settings',
      caption: 'Google Maps → Profile photo → Settings',
      asset: 'assets/images/export_step_1.png',
    ),
    (
      tab: '2. Privacy',
      caption: 'Tap Location & privacy',
      asset: 'assets/images/export_step_2.png',
    ),
    (
      tab: '3. Export',
      caption: 'Tap Export Timeline data → Save JSON',
      asset: 'assets/images/export_step_3.png',
    ),
  ];

  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startAutoAdvance();
  }

  void _startAutoAdvance() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _steps.length);
    });
  }

  void _selectStep(int i) {
    setState(() => _index = i);
    _startAutoAdvance();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final step = _steps[_index];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.chromeSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.file_download_outlined,
                size: 14,
                color: p.accentGold,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'How to get Timeline.json',
                  style: TextStyle(
                    color: p.chromeTextPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 3 tappable step pills
          Row(
            children: List.generate(_steps.length, (i) {
              final selected = i == _index;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == _steps.length - 1 ? 0 : 6),
                  child: InkWell(
                    onTap: () => _selectStep(i),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: selected
                            ? p.accentGold
                            : p.chromeBg.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _steps[i].tab,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: selected ? p.chromeBg : p.chromeTextSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),

          const SizedBox(height: 9),

          // Smooth native 60fps crossfade of cropped static PNG strip
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 98,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Image.asset(
                  step.asset,
                  key: ValueKey(step.asset),
                  width: double.infinity,
                  height: 98,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: p.chromeBg,
                    alignment: Alignment.center,
                    child: Text(
                      step.caption,
                      style: TextStyle(
                        color: p.chromeTextSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 7),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Text(
              step.caption,
              key: ValueKey(step.caption),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.chromeTextSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyBadge extends StatelessWidget {
  final AtlasPalette palette;

  const _PrivacyBadge({required this.palette});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.verified_user_outlined,
          size: 14,
          color: palette.trainTint,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '100% On-Device · Offline · Zero Data Uploaded',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Modal bottom sheet showing full iOS, Android, and Google Takeout steps
/// with crisp static cropped previews (zero GIF lag).
class ExportGuideSheet extends StatelessWidget {
  final AtlasPalette palette;

  const ExportGuideSheet({super.key, required this.palette});

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.82;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: palette.chromeBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: palette.accentGold.withValues(alpha: 0.25)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.progressTrack,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Export Google Maps Timeline',
                style: TextStyle(
                  color: palette.chromeTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              _StepBlock(
                title: 'On iPhone (iOS Google Maps)',
                steps:
                    '1. Open Google Maps → Tap your profile photo (top right)\n'
                    '2. Scroll down and tap Settings\n'
                    '3. Tap Location & privacy\n'
                    '4. Tap Export Timeline data → Save JSON to Files',
                palette: palette,
              ),
              const SizedBox(height: 12),
              _StepBlock(
                title: 'On Android',
                steps:
                    '1. Open Phone Settings → Location → Location services\n'
                    '2. Tap Timeline → Export Timeline data\n'
                    '3. Save Timeline.json and upload it here',
                palette: palette,
              ),
              const SizedBox(height: 12),
              _StepBlock(
                title: 'Legacy Google Takeout',
                steps:
                    'Also supports Takeout .zip archives, Records.json, and Semantic Location History JSON files.',
                palette: palette,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepBlock extends StatelessWidget {
  final String title;
  final String steps;
  final AtlasPalette palette;

  const _StepBlock({
    required this.title,
    required this.steps,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.chromeSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: palette.accentGold,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            steps,
            style: TextStyle(
              color: palette.chromeTextPrimary.withValues(alpha: 0.9),
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
