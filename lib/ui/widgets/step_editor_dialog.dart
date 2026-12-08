import 'package:flutter/material.dart';

import '../../core/models/platform_capabilities.dart';
import '../../core/models/sequence_step.dart';

class StepEditorDialog extends StatefulWidget {
  const StepEditorDialog({
    super.key,
    this.initialStep,
    required this.existingSteps,
    required this.capabilities,
    required this.onCaptureCoordinate,
  });

  final SequenceStep? initialStep;
  final List<SequenceStep> existingSteps;
  final PlatformCapabilities capabilities;
  final Future<({int x, int y})?> Function() onCaptureCoordinate;

  @override
  State<StepEditorDialog> createState() => _StepEditorDialogState();
}

class _StepEditorDialogState extends State<StepEditorDialog> {
  late StepType _type;
  late MouseButton _button;
  late TextEditingController _labelCtrl;
  late TextEditingController _xCtrl;
  late TextEditingController _yCtrl;
  late TextEditingController _delayBeforeCtrl;
  late TextEditingController _delayAfterCtrl;
  late TextEditingController _durationCtrl;
  late TextEditingController _repeatCtrl;
  int _targetStepIndex = 0;
  bool _capturing = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final s = widget.initialStep;
    _type = s?.type ?? StepType.click;
    _button = s?.button ?? MouseButton.left;
    _labelCtrl = TextEditingController(text: s?.label ?? '');
    _xCtrl = TextEditingController(text: '${s?.x ?? 400}');
    _yCtrl = TextEditingController(text: '${s?.y ?? 300}');
    _delayBeforeCtrl = TextEditingController(text: '${s?.delayBeforeMs ?? 0}');
    _delayAfterCtrl = TextEditingController(text: '${s?.delayAfterMs ?? 250}');
    _durationCtrl = TextEditingController(text: '${s?.durationMs ?? 1000}');
    _repeatCtrl = TextEditingController(text: '${s?.repeatCount ?? 1}');
    _targetStepIndex = s?.targetStepIndex ?? 0;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _xCtrl.dispose();
    _yCtrl.dispose();
    _delayBeforeCtrl.dispose();
    _delayAfterCtrl.dispose();
    _durationCtrl.dispose();
    _repeatCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleCapture() async {
    setState(() {
      _capturing = true;
      _errorText = null;
    });
    final coords = await widget.onCaptureCoordinate();
    if (!mounted) return;
    setState(() {
      _capturing = false;
      if (coords != null) {
        _xCtrl.text = '${coords.x}';
        _yCtrl.text = '${coords.y}';
      } else {
        _errorText =
            'Coordinate capture timed out or was cancelled. You can enter X and Y manually.';
      }
    });
  }

  void _save() {
    final x = int.tryParse(_xCtrl.text.trim());
    final y = int.tryParse(_yCtrl.text.trim());
    final delayBefore = int.tryParse(_delayBeforeCtrl.text.trim());
    final delayAfter = int.tryParse(_delayAfterCtrl.text.trim());
    final duration = int.tryParse(_durationCtrl.text.trim());
    final repeat = int.tryParse(_repeatCtrl.text.trim());

    if (_type == StepType.click && (x == null || y == null || x < 0 || y < 0)) {
      setState(() => _errorText = 'Enter valid non-negative X and Y coordinates.');
      return;
    }
    if (delayBefore == null || delayBefore < 0 || delayAfter == null || delayAfter < 0) {
      setState(() => _errorText = 'Delays must be 0 ms or greater.');
      return;
    }
    if (_type == StepType.wait && (duration == null || duration < 1)) {
      setState(() => _errorText = 'Wait duration must be at least 1 ms.');
      return;
    }
    if (repeat == null || repeat < 1) {
      setState(() => _errorText = 'Repeat count must be at least 1.');
      return;
    }
    if (_type == StepType.repeatStep && widget.existingSteps.isEmpty) {
      setState(() => _errorText = 'Add at least one Click or Wait step first.');
      return;
    }

    final step = SequenceStep(
      id: widget.initialStep?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      type: _type,
      label: _labelCtrl.text.trim(),
      x: x ?? 0,
      y: y ?? 0,
      button: _button,
      delayBeforeMs: delayBefore,
      delayAfterMs: delayAfter,
      durationMs: duration ?? 1000,
      repeatCount: repeat,
      targetStepIndex: _targetStepIndex,
    );
    Navigator.of(context).pop(step);
  }

  @override
  Widget build(BuildContext context) {
    final canCapture = widget.capabilities.canCaptureScreenCoordinates;

    return AlertDialog(
      title: Text(widget.initialStep == null ? 'Add Sequence Step' : 'Edit Step'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<StepType>(
                initialValue: _type,
                decoration: const InputDecoration(
                  labelText: 'Action Type',
                  border: OutlineInputBorder(),
                ),
                items: StepType.values
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(t.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _type = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Step Name (optional)',
                  hintText: 'e.g. Click Submit Button',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              if (_type == StepType.click) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _xCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'X Coordinate',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _yCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Y Coordinate',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: canCapture && !_capturing ? _handleCapture : null,
                  icon: _capturing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location),
                  label: Text(
                    _capturing
                        ? 'Click anywhere on screen to capture...'
                        : canCapture
                            ? 'Capture Coordinate from Screen'
                            : 'Screen Capture Unavailable on ${widget.capabilities.platform.displayName}',
                  ),
                ),
                const SizedBox(height: 12),
                if (widget.capabilities.platform.isDesktop)
                  DropdownButtonFormField<MouseButton>(
                    initialValue: _button,
                    decoration: const InputDecoration(
                      labelText: 'Mouse Button',
                      border: OutlineInputBorder(),
                    ),
                    items: MouseButton.values
                        .map(
                          (b) => DropdownMenuItem(
                            value: b,
                            child: Text(b.displayName),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _button = val);
                    },
                  ),
                const SizedBox(height: 12),
              ],
              if (_type == StepType.wait) ...[
                TextField(
                  controller: _durationCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Wait Duration (ms)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_type == StepType.repeatStep) ...[
                if (widget.existingSteps.isEmpty)
                  const Text(
                    'Add another step first so this Repeat Step has a target.',
                    style: TextStyle(color: Colors.orange),
                  )
                else
                  DropdownButtonFormField<int>(
                    initialValue: _targetStepIndex.clamp(0, widget.existingSteps.length - 1),
                    decoration: const InputDecoration(
                      labelText: 'Step to Repeat',
                      border: OutlineInputBorder(),
                    ),
                    items: List.generate(widget.existingSteps.length, (i) {
                      final s = widget.existingSteps[i];
                      return DropdownMenuItem(
                        value: i,
                        child: Text('Step ${i + 1}: ${s.effectiveLabel(i)}'),
                      );
                    }),
                    onChanged: (val) {
                      if (val != null) setState(() => _targetStepIndex = val);
                    },
                  ),
                const SizedBox(height: 12),
              ],
              if (_type != StepType.pause) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _delayBeforeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Delay Before (ms)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _delayAfterCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Delay After (ms)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _repeatCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Repeat Count',
                    border: OutlineInputBorder(),
                  ),
                ),
              ] else ...[
                const Text(
                  'Execution will pause at this step until you press Resume.',
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorText!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save Step'),
        ),
      ],
    );
  }
}
