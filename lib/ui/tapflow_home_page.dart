import 'package:flutter/material.dart';

import '../core/models/click_profile.dart';
import '../core/models/execution_state.dart';
import '../core/models/platform_capabilities.dart';
import '../core/models/sequence_step.dart';
import '../state/tapflow_controller.dart';
import 'widgets/shortcut_dialog.dart';
import 'widgets/step_editor_dialog.dart';

class TapFlowHomePage extends StatefulWidget {
  const TapFlowHomePage({super.key, required this.controller});

  final TapFlowController controller;

  @override
  State<TapFlowHomePage> createState() => _TapFlowHomePageState();
}

class _TapFlowHomePageState extends State<TapFlowHomePage> {
  TapFlowController get _ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    _ctrl.initialize();
  }

  String _formatElapsed(int ms) {
    final totalSeconds = ms ~/ 1000;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    final tenths = ((ms % 1000) ~/ 100).toString();
    return '$minutes:$seconds.$tenths';
  }

  Future<void> _handleStart() async {
    final profile = _ctrl.activeProfile;
    if (profile == null) return;

    final validation = _ctrl.validateForStart();
    if (!validation.isValid) {
      await _ctrl.startSequence();
      return;
    }

    if (profile.runLimit.isUnlimited) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm Unlimited Run'),
          content: Text(
            'This profile is set to run indefinitely until you stop it.\n\n'
            '${_ctrl.capabilities.canGlobalEmergencyShortcut ? 'Press ${profile.emergencyShortcut} or click Emergency Stop at any time to halt.' : 'Use the Stop button${_ctrl.capabilities.platform == TapFlowPlatform.android ? ' or notification Stop action' : ''} to halt.'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Start Unlimited Run'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    await _ctrl.startSequence();
  }

  Future<void> _showProfileNameDialog({required bool isRename}) async {
    final current = _ctrl.activeProfile;
    final textCtrl = TextEditingController(
      text: isRename ? (current?.name ?? '') : '',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isRename ? 'Rename Profile' : 'New Profile'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Profile Name',
            hintText: 'e.g. Form Entry Helper',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
            child: Text(isRename ? 'Save' : 'Create'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (result != null && result.isNotEmpty) {
      if (isRename) {
        await _ctrl.renameActiveProfile(result);
      } else {
        await _ctrl.createProfile(result);
      }
    }
  }

  Future<void> _openStepEditor({int? index, StepType? presetType}) async {
    final profile = _ctrl.activeProfile;
    if (profile == null) return;
    final initial = index != null
        ? profile.steps[index]
        : (presetType != null
            ? SequenceStep(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                type: presetType,
              )
            : null);

    final edited = await showDialog<SequenceStep>(
      context: context,
      builder: (ctx) => StepEditorDialog(
        initialStep: initial,
        existingSteps: profile.steps,
        capabilities: _ctrl.capabilities,
        onCaptureCoordinate: _ctrl.captureCoordinateFromScreen,
      ),
    );
    if (edited != null) {
      if (index != null) {
        await _ctrl.updateStep(index, edited);
      } else {
        await _ctrl.addStep(edited);
      }
    }
  }

  Future<void> _quickPickCoordinate(int index) async {
    final profile = _ctrl.activeProfile;
    if (profile == null || index < 0 || index >= profile.steps.length) return;
    final coords = await _ctrl.captureCoordinateFromScreen();
    if (coords == null) return;
    final step = profile.steps[index];
    await _ctrl.updateStep(index, step.copyWith(x: coords.x, y: coords.y));
  }

  Future<void> _openShortcutDialog() async {
    final profile = _ctrl.activeProfile;
    if (profile == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => ShortcutDialog(
        currentShortcut: profile.emergencyShortcut,
        onApply: _ctrl.applyEmergencyShortcut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final caps = _ctrl.capabilities;
        final snap = _ctrl.snapshot;
        final profile = _ctrl.activeProfile;
        final isRunning = snap.status == ExecutionStatus.running;
        final isPaused = snap.status == ExecutionStatus.paused;
        final isStopped = snap.status == ExecutionStatus.stopped;
        final width = MediaQuery.sizeOf(context).width;
        final isCompactAppBar = width < 960;
        final isNarrow = width < 520;
        final needsAttentionBanner = !caps.canExecuteSequences;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF0F172A),
            surfaceTintColor: Colors.transparent,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.touch_app_rounded,
                    size: 20,
                    color: Color(0xFF60A5FA),
                  ),
                ),
                const SizedBox(width: 10),
                const Flexible(
                  child: Text(
                    'TapFlow',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                ),
                const SizedBox(width: 10),
                _StatusPill(status: snap.status),
                if (!isCompactAppBar && !needsAttentionBanner) ...[
                  const SizedBox(width: 8),
                  _PlatformChip(capabilities: caps),
                ],
              ],
            ),
            actions: [
              if (!isCompactAppBar &&
                  caps.canGlobalEmergencyShortcut &&
                  profile != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    avatar: const Icon(Icons.keyboard_rounded, size: 16),
                    label: Text(profile.emergencyShortcut),
                    tooltip: 'Change emergency-stop shortcut',
                    onPressed: isStopped ? _openShortcutDialog : null,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isStopped ? null : _ctrl.emergencyStop,
                  icon: const Icon(Icons.stop_circle_rounded, size: 18),
                  label: Text(isNarrow ? 'Stop' : 'Emergency Stop'),
                ),
              ),
            ],
          ),
          body: !_ctrl.initialized
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 900;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (needsAttentionBanner) ...[
                            _PlatformBanner(
                              capabilities: caps,
                              onOpenSettings: _ctrl.openPermissionSettings,
                              onRefresh: _ctrl.refreshCapabilities,
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_ctrl.shortcutError != null) ...[
                            _ErrorBanner(
                              message: _ctrl.shortcutError!,
                              onDismiss: null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_ctrl.bannerError != null ||
                              snap.lastError != null) ...[
                            _ErrorBanner(
                              message: _ctrl.bannerError ?? snap.lastError!,
                              onDismiss: _ctrl.clearBannerError,
                            ),
                            const SizedBox(height: 12),
                          ],
                          _ProfileBar(
                            profiles: _ctrl.profiles,
                            selectedIndex: _ctrl.selectedProfileIndex,
                            isStopped: isStopped,
                            onSelect: _ctrl.selectProfile,
                            onCreate: () =>
                                _showProfileNameDialog(isRename: false),
                            onRename: () =>
                                _showProfileNameDialog(isRename: true),
                            onDelete: _ctrl.profiles.length > 1 && isStopped
                                ? _ctrl.deleteActiveProfile
                                : null,
                          ),
                          const SizedBox(height: 14),
                          if (profile != null)
                            isWide
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: _SequencePanel(
                                          profile: profile,
                                          snapshot: snap,
                                          capabilities: caps,
                                          isStopped: isStopped,
                                          onQuickAdd: (t) =>
                                              _openStepEditor(presetType: t),
                                          onEdit: (i) =>
                                              _openStepEditor(index: i),
                                          onPickLocation: _quickPickCoordinate,
                                          onDelete: _ctrl.removeStep,
                                          onMoveUp: (i) =>
                                              _ctrl.moveStep(i, i - 1),
                                          onMoveDown: (i) =>
                                              _ctrl.moveStep(i, i + 1),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        flex: 2,
                                        child: _ControlsAndTelemetryPanel(
                                          profile: profile,
                                          capabilities: caps,
                                          snapshot: snap,
                                          validationErrors:
                                              _ctrl.currentValidation.errors,
                                          elapsedText:
                                              _formatElapsed(snap.elapsedMs),
                                          isRunning: isRunning,
                                          isPaused: isPaused,
                                          isStopped: isStopped,
                                          onStart: _handleStart,
                                          onPause: _ctrl.pauseSequence,
                                          onResume: _ctrl.resumeSequence,
                                          onStop: _ctrl.stopSequence,
                                          onUpdateRunLimit:
                                              _ctrl.updateRunLimit,
                                          onEditShortcut: _openShortcutDialog,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      _ControlsAndTelemetryPanel(
                                        profile: profile,
                                        capabilities: caps,
                                        snapshot: snap,
                                        validationErrors:
                                            _ctrl.currentValidation.errors,
                                        elapsedText:
                                            _formatElapsed(snap.elapsedMs),
                                        isRunning: isRunning,
                                        isPaused: isPaused,
                                        isStopped: isStopped,
                                        onStart: _handleStart,
                                        onPause: _ctrl.pauseSequence,
                                        onResume: _ctrl.resumeSequence,
                                        onStop: _ctrl.stopSequence,
                                        onUpdateRunLimit: _ctrl.updateRunLimit,
                                        onEditShortcut: _openShortcutDialog,
                                      ),
                                      const SizedBox(height: 14),
                                      _SequencePanel(
                                        profile: profile,
                                        snapshot: snap,
                                        capabilities: caps,
                                        isStopped: isStopped,
                                        onQuickAdd: (t) =>
                                            _openStepEditor(presetType: t),
                                        onEdit: (i) =>
                                            _openStepEditor(index: i),
                                        onPickLocation: _quickPickCoordinate,
                                        onDelete: _ctrl.removeStep,
                                        onMoveUp: (i) =>
                                            _ctrl.moveStep(i, i - 1),
                                        onMoveDown: (i) =>
                                            _ctrl.moveStep(i, i + 1),
                                      ),
                                    ],
                                  ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final ExecutionStatus status;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;

    switch (status) {
      case ExecutionStatus.running:
        bg = const Color(0xFF064E3B);
        fg = const Color(0xFF34D399);
        icon = Icons.play_circle_filled_rounded;
        break;
      case ExecutionStatus.paused:
        bg = const Color(0xFF78350F);
        fg = const Color(0xFFFBBF24);
        icon = Icons.pause_circle_filled_rounded;
        break;
      case ExecutionStatus.stopped:
        bg = const Color(0xFF1E293B);
        fg = const Color(0xFF94A3B8);
        icon = Icons.stop_circle_outlined;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
          Text(
            status.displayName,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformChip extends StatelessWidget {
  const _PlatformChip({required this.capabilities});

  final PlatformCapabilities capabilities;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.verified_user_rounded,
            size: 13,
            color: Color(0xFF34D399),
          ),
          const SizedBox(width: 5),
          Text(
            '${capabilities.platform.displayName} Ready',
            style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
          ),
        ],
      ),
    );
  }
}

class _PlatformBanner extends StatelessWidget {
  const _PlatformBanner({
    required this.capabilities,
    required this.onOpenSettings,
    required this.onRefresh,
  });

  final PlatformCapabilities capabilities;
  final VoidCallback onOpenSettings;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF451A03).withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFD97706)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded, color: Color(0xFFFBBF24)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    capabilities.statusHeadline,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFFFEF3C7),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    capabilities.permissionExplanation,
                    style: const TextStyle(color: Color(0xFFFDE68A)),
                  ),
                  if (capabilities.limitationNotice != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      capabilities.limitationNotice!,
                      style: const TextStyle(
                        color: Color(0xFFFCD34D),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (capabilities.canOpenPermissionSettings) ...[
              const SizedBox(width: 8),
              Column(
                children: [
                  FilledButton.tonal(
                    onPressed: onOpenSettings,
                    child: const Text('Open Settings'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: onRefresh,
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF450A0A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEF4444)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFF87171)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFFFECACA)),
            ),
          ),
          if (onDismiss != null)
            TextButton(
              onPressed: onDismiss,
              child: const Text('Dismiss'),
            ),
        ],
      ),
    );
  }
}

class _ProfileBar extends StatelessWidget {
  const _ProfileBar({
    required this.profiles,
    required this.selectedIndex,
    required this.isStopped,
    required this.onSelect,
    required this.onCreate,
    required this.onRename,
    required this.onDelete,
  });

  final List<ClickProfile> profiles;
  final int selectedIndex;
  final bool isStopped;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;
  final VoidCallback onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Profile',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF94A3B8),
              ),
            ),
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<int>(
                initialValue: selectedIndex,
                isExpanded: true,
                isDense: true,
                decoration: const InputDecoration(
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: List.generate(profiles.length, (i) {
                  return DropdownMenuItem(
                    value: i,
                    child: Text(
                      profiles[i].name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
                onChanged: isStopped
                    ? (idx) {
                        if (idx != null) onSelect(idx);
                      }
                    : null,
              ),
            ),
            OutlinedButton.icon(
              onPressed: isStopped ? onCreate : null,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New'),
            ),
            OutlinedButton.icon(
              onPressed: isStopped ? onRename : null,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Rename'),
            ),
            IconButton(
              tooltip: 'Delete Profile',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _SequencePanel extends StatelessWidget {
  const _SequencePanel({
    required this.profile,
    required this.snapshot,
    required this.capabilities,
    required this.isStopped,
    required this.onQuickAdd,
    required this.onEdit,
    required this.onPickLocation,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final ClickProfile profile;
  final ExecutionSnapshot snapshot;
  final PlatformCapabilities capabilities;
  final bool isStopped;
  final ValueChanged<StepType> onQuickAdd;
  final ValueChanged<int> onEdit;
  final ValueChanged<int> onPickLocation;
  final ValueChanged<int> onDelete;
  final ValueChanged<int> onMoveUp;
  final ValueChanged<int> onMoveDown;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                const Text(
                  'Sequence',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed:
                          isStopped ? () => onQuickAdd(StepType.click) : null,
                      icon: const Icon(Icons.ads_click_rounded, size: 16),
                      label: const Text('+ Click'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          isStopped ? () => onQuickAdd(StepType.wait) : null,
                      icon: const Icon(Icons.hourglass_bottom_rounded, size: 16),
                      label: const Text('+ Wait'),
                    ),
                    OutlinedButton.icon(
                      onPressed: isStopped
                          ? () => onQuickAdd(StepType.repeatStep)
                          : null,
                      icon: const Icon(Icons.repeat_rounded, size: 16),
                      label: const Text('+ Repeat'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          isStopped ? () => onQuickAdd(StepType.pause) : null,
                      icon: const Icon(Icons.pause_rounded, size: 16),
                      label: const Text('+ Pause'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (profile.steps.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: const Text(
                  'No steps yet. Use "+ Click" or "+ Wait" above to build your sequence.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: profile.steps.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final step = profile.steps[index];
                  final isActive = snapshot.status != ExecutionStatus.stopped &&
                      snapshot.currentStepIndex == index;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? const Color(0xFF1D4ED8).withValues(alpha: 0.25)
                          : const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isActive
                            ? const Color(0xFF60A5FA)
                            : const Color(0xFF334155),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                step.effectiveLabel(index),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _describeStep(step),
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (step.type == StepType.click &&
                            capabilities.canCaptureScreenCoordinates)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: ActionChip(
                              avatar: const Icon(Icons.my_location, size: 14),
                              label: const Text('Pick'),
                              tooltip: 'Pick new screen coordinate',
                              onPressed: isStopped
                                  ? () => onPickLocation(index)
                                  : null,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Move Up',
                          onPressed: isStopped && index > 0
                              ? () => onMoveUp(index)
                              : null,
                          icon: const Icon(Icons.arrow_upward, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Move Down',
                          onPressed:
                              isStopped && index < profile.steps.length - 1
                                  ? () => onMoveDown(index)
                                  : null,
                          icon: const Icon(Icons.arrow_downward, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Edit Step',
                          onPressed: isStopped ? () => onEdit(index) : null,
                          icon: const Icon(Icons.edit_outlined, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Delete Step',
                          onPressed: isStopped ? () => onDelete(index) : null,
                          icon: const Icon(Icons.delete_outline, size: 17),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  String _describeStep(SequenceStep step) {
    switch (step.type) {
      case StepType.click:
        return '${step.button.displayName} • (${step.x}, ${step.y}) • '
            'Delay ${step.delayBeforeMs}/${step.delayAfterMs}ms • ×${step.repeatCount}';
      case StepType.wait:
        return 'Wait ${step.durationMs}ms • ×${step.repeatCount}';
      case StepType.repeatStep:
        return 'Repeats Step ${step.targetStepIndex + 1} ×${step.repeatCount}';
      case StepType.pause:
        return 'Pauses until Resume';
    }
  }
}

class _ControlsAndTelemetryPanel extends StatefulWidget {
  const _ControlsAndTelemetryPanel({
    required this.profile,
    required this.capabilities,
    required this.snapshot,
    required this.validationErrors,
    required this.elapsedText,
    required this.isRunning,
    required this.isPaused,
    required this.isStopped,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onUpdateRunLimit,
    required this.onEditShortcut,
  });

  final ClickProfile profile;
  final PlatformCapabilities capabilities;
  final ExecutionSnapshot snapshot;
  final List<String> validationErrors;
  final String elapsedText;
  final bool isRunning;
  final bool isPaused;
  final bool isStopped;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final ValueChanged<RunLimit> onUpdateRunLimit;
  final VoidCallback onEditShortcut;

  @override
  State<_ControlsAndTelemetryPanel> createState() =>
      _ControlsAndTelemetryPanelState();
}

class _ControlsAndTelemetryPanelState
    extends State<_ControlsAndTelemetryPanel> {
  late TextEditingController _limitValueCtrl;

  @override
  void initState() {
    super.initState();
    _limitValueCtrl =
        TextEditingController(text: '${widget.profile.runLimit.value}');
  }

  @override
  void didUpdateWidget(covariant _ControlsAndTelemetryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.profile.runLimit.value != widget.profile.runLimit.value) {
      _limitValueCtrl.text = '${widget.profile.runLimit.value}';
    }
  }

  @override
  void dispose() {
    _limitValueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canExecute = widget.capabilities.canExecuteSequences;
    final limit = widget.profile.runLimit;
    final snap = widget.snapshot;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Controls',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    if (widget.capabilities.canGlobalEmergencyShortcut)
                      TextButton.icon(
                        onPressed:
                            widget.isStopped ? widget.onEditShortcut : null,
                        icon: const Icon(Icons.keyboard_rounded, size: 15),
                        label: Text(widget.profile.emergencyShortcut),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: canExecute && widget.isStopped
                            ? widget.onStart
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Start'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.isRunning)
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: widget.onPause,
                          icon: const Icon(Icons.pause_rounded),
                          label: const Text('Pause'),
                        ),
                      ),
                    if (widget.isPaused)
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: widget.onResume,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Resume'),
                        ),
                      ),
                    if (!widget.isStopped) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onStop,
                          icon: const Icon(Icons.stop_rounded),
                          label: const Text('Stop'),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<RunLimitMode>(
                  initialValue: limit.mode,
                  decoration: const InputDecoration(
                    labelText: 'Run Limit',
                  ),
                  items: RunLimitMode.values
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text(m.displayName),
                        ),
                      )
                      .toList(),
                  onChanged: widget.isStopped
                      ? (mode) {
                          if (mode != null) {
                            widget.onUpdateRunLimit(limit.copyWith(mode: mode));
                          }
                        }
                      : null,
                ),
                if (!limit.isUnlimited) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _limitValueCtrl,
                    enabled: widget.isStopped,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: limit.mode == RunLimitMode.cycles
                          ? 'Cycles'
                          : limit.mode == RunLimitMode.clicks
                              ? 'Max Clicks'
                              : 'Max Seconds',
                    ),
                    onChanged: (val) {
                      final parsed = int.tryParse(val.trim());
                      if (parsed != null && parsed >= 1) {
                        widget.onUpdateRunLimit(limit.copyWith(value: parsed));
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Live Telemetry',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Current Step',
                        value: snap.currentStepIndex >= 0
                            ? '#${snap.currentStepIndex + 1}'
                            : 'Idle',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'Coordinates',
                        value: snap.currentX != null && snap.currentY != null
                            ? '${snap.currentX}, ${snap.currentY}'
                            : '—',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Elapsed',
                        value: widget.elapsedText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'Clicks / Cycles',
                        value: '${snap.completedClicks} / ${snap.completedCycles}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (widget.validationErrors.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            color: const Color(0xFF451A03).withValues(alpha: 0.45),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFFD97706)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Check Settings',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFDE68A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...widget.validationErrors.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $e',
                        style: const TextStyle(color: Color(0xFFFCD34D)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
