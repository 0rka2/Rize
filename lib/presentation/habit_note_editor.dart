import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/localized.dart';

import '../data/habit_repository.dart';
import '../domain/habit.dart';
import '../theme/app_colors.dart';
import 'habit_icons.dart';
import 'unsaved_changes.dart';

typedef SavedHabitNote = ({DateTime day, String content, String? imagePath});

Future<SavedHabitNote?> showHabitNoteEditor(
  BuildContext context, {
  required DateTime day,
  required Habit habit,
  required Map<String, String> notes,
  Map<String, String> imagePaths = const {},
  required HabitRepository repository,
  required bool allowDateChange,
  Future<Habit?> Function(DateTime, bool)? onSetSlip,
}) => showModalBottomSheet<SavedHabitNote>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  enableDrag: false,
  builder:
      (_) => _NoteEditor(
        day: DateUtils.dateOnly(day),
        habit: habit,
        notes: notes,
        imagePaths: imagePaths,
        repository: repository,
        allowDateChange: allowDateChange,
        onSetSlip: onSetSlip,
      ),
);

class _NoteEditor extends StatefulWidget {
  const _NoteEditor({
    required this.day,
    required this.habit,
    required this.notes,
    required this.imagePaths,
    required this.repository,
    required this.allowDateChange,
    required this.onSetSlip,
  });

  final DateTime day;
  final Habit habit;
  final Map<String, String> notes;
  final Map<String, String> imagePaths;
  final HabitRepository repository;
  final bool allowDateChange;
  final Future<Habit?> Function(DateTime, bool)? onSetSlip;

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final TextEditingController _controller;
  late DateTime _day;
  late Habit _habit;
  late String? _imagePath;
  Uint8List? _imageBytes;
  String? _imageExtension;
  bool _choosingDate = false;
  bool _saving = false;
  String? _error;

  String? get _existingNote => widget.notes[dayKey(_day)];

  @override
  void initState() {
    super.initState();
    _day = widget.day;
    _habit = widget.habit;
    _controller = TextEditingController(text: _existingNote);
    _imagePath = widget.imagePaths[dayKey(_day)];
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasUnsavedChanges =>
      _controller.text.trim() != (_existingNote ?? '') ||
      _imageBytes != null ||
      _imagePath != widget.imagePaths[dayKey(_day)];

  Future<void> _chooseImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder:
          (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt_rounded),
                  title: Text(l10n(context).noteCamera),
                  onTap: () => Navigator.pop(context, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_rounded),
                  title: Text(l10n(context).noteGallery),
                  onTap: () => Navigator.pop(context, ImageSource.gallery),
                ),
              ],
            ),
          ),
    );
    if (source == null || !mounted) return;
    try {
      XFile? picked;
      if (source == ImageSource.camera) {
        var cameraPermission = await Permission.camera.status;
        if (!cameraPermission.isGranted) {
          cameraPermission = await Permission.camera.request();
        }
        if (!cameraPermission.isGranted) {
          if (cameraPermission.isPermanentlyDenied) await openAppSettings();
          return;
        }
        if (!mounted) return;
        picked = await Navigator.of(context).push<XFile?>(
          MaterialPageRoute(builder: (_) => const _NoteCameraScreen()),
        );
      } else {
        if (!await _requestGalleryPermission()) return;
        if (!mounted) return;
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!mounted) return;
        picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
      }
      if (picked == null) return;
      final selectedImage = picked;
      final bytes = await selectedImage.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageExtension =
            selectedImage.path
                .split(Platform.pathSeparator)
                .last
                .split('.')
                .last;
        _imagePath = null;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l10n(context).noteImageError);
    }
  }

  Future<bool> _requestGalleryPermission() async {
    var status = await Permission.photos.status;
    if (status.isGranted || status.isLimited) return true;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }

    status = await Permission.photos.request();
    if (status.isGranted || status.isLimited) return true;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }

    final storageStatus = await Permission.storage.status;
    if (storageStatus.isGranted) return true;
    if (storageStatus.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }
    status = await Permission.storage.request();
    if (status.isPermanentlyDenied) await openAppSettings();
    return status.isGranted;
  }

  Future<void> _openImageViewer() {
    final ImageProvider<Object> imageProvider =
        _imageBytes != null
            ? MemoryImage(_imageBytes!)
            : FileImage(File(_imagePath!));
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: l10n(context).noteCloseImage,
      barrierColor: Colors.black54,
      pageBuilder:
          (context, animation, secondaryAnimation) => SafeArea(
            child: _NoteImageViewer(
              imageProvider: imageProvider,
              closeLabel: l10n(context).noteCloseImage,
              errorLabel: l10n(context).noteImageError,
            ),
          ),
    );
  }

  void _selectDate(DateTime day) {
    setState(() {
      final selectedNote = widget.notes[dayKey(day)];
      if (!DateUtils.isSameDay(day, _day) &&
          (selectedNote != null || _existingNote != null)) {
        _controller.text = selectedNote ?? '';
      }
      if (!DateUtils.isSameDay(day, _day)) {
        _imagePath = widget.imagePaths[dayKey(day)];
        _imageBytes = null;
        _imageExtension = null;
      }
      _day = day;
      _choosingDate = false;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_existingNote == null && !canCreateHabitNoteOn(_day)) {
      setState(() => _error = l10n(context).futureNoteError);
      return;
    }
    final content = _controller.text.trim();
    if (_existingNote == null && content.isEmpty) {
      setState(() => _error = l10n(context).emptyNoteError);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final imagePath = await widget.repository.saveNote(
        widget.habit.id,
        _day,
        content,
        imageBytes: _imageBytes,
        imageExtension: _imageExtension,
        removeImage: _imagePath == null && _imageBytes == null,
      );
      if (mounted) {
        Navigator.pop(context, (
          day: _day,
          content: content,
          imagePath: imagePath,
        ));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l10n(context).noteSaveRetry;
      });
    }
  }

  Future<void> _setSlip(bool isSlip) async {
    final onSetSlip = widget.onSetSlip;
    if (_saving || onSetSlip == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await onSetSlip(_day, isSlip);
      if (updated == null) throw StateError(l10n(context).slipSaveErrorTitle);
      if (!mounted) return;
      setState(() {
        _habit = updated;
        _saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l10n(context).slipSaveError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final habit = _habit;
    final dateLabel = MaterialLocalizations.of(context).formatMediumDate(_day);
    final field = TextField(
      controller: _controller,
      readOnly: _saving,
      minLines: 3,
      maxLines: 6,
      maxLength: 500,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        hintText: l10n(context).notePrompt,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
    );
    final imagePreview =
        _imageBytes != null
            ? Image.memory(_imageBytes!, fit: BoxFit.cover)
            : _imagePath != null
            ? Image.file(
              File(_imagePath!),
              fit: BoxFit.cover,
              errorBuilder:
                  (context, error, stackTrace) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(l10n(context).noteImageError),
                    ),
                  ),
            )
            : null;
    final saveButton = FilledButton(
      onPressed: _saving ? null : _save,
      child: Text(_saving ? l10n(context).saving : l10n(context).save),
    );
    final error = _error;
    final errorText =
        error == null
            ? null
            : Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            );

    final color = Color(habit.colorValue);
    return UnsavedChangesGuard(
      color: color,
      hasUnsavedChanges: () => _hasUnsavedChanges,
      isSaving: () => _saving,
      onSave: _save,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child:
                _choosingDate
                    ? Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            tooltip: l10n(context).backToNote,
                            onPressed:
                                () => setState(() => _choosingDate = false),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        ),
                        _NoteCalendar(
                          initialDate: _day,
                          onDateChanged: _selectDate,
                        ),
                      ],
                    )
                    : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.14),
                            foregroundColor: color,
                            child: Icon(habitIcon(habit.icon)),
                          ),
                          title: Text(habit.name),
                          subtitle: Text(
                            DateUtils.isSameDay(_day, DateTime.now())
                                ? l10n(context).today
                                : dateLabel,
                          ),
                          trailing: IconButton(
                            tooltip: l10n(context).closeNoteEditor,
                            onPressed:
                                _saving
                                    ? null
                                    : () => Navigator.maybePop(context),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        field,
                        if (imagePreview != null) ...[
                          const SizedBox(height: 12),
                          GestureDetector(
                            onTap: _openImageViewer,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 240,
                                ),
                                child: imagePreview,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                        ],
                        if (errorText != null) errorText,
                        Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: l10n(context).noteAddImage,
                              onPressed: _saving ? null : _chooseImage,
                              style: IconButton.styleFrom(
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.14),
                                foregroundColor:
                                    Theme.of(context).colorScheme.primary,
                              ),
                              icon: const Icon(
                                Icons.add_photo_alternate_rounded,
                              ),
                            ),
                            if (imagePreview != null)
                              IconButton(
                                tooltip: l10n(context).noteRemoveImage,
                                onPressed:
                                    _saving
                                        ? null
                                        : () => setState(() {
                                          _imagePath = null;
                                          _imageBytes = null;
                                          _imageExtension = null;
                                        }),
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            const SizedBox(width: 8),
                            if (widget.allowDateChange) ...[
                              IconButton.filledTonal(
                                tooltip: l10n(context).chooseNoteDate,
                                onPressed:
                                    _saving
                                        ? null
                                        : () {
                                          FocusScope.of(context).unfocus();
                                          setState(() => _choosingDate = true);
                                        },
                                icon: const Icon(Icons.calendar_today_rounded),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(child: saveButton),
                          ],
                        ),
                        if (habit.type == HabitType.quit)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l10n(context).markAsSlip),
                            value: habit.isQuitSlipOn(_day),
                            activeTrackColor: color,
                            activeThumbColor: AppColors.offWhite,
                            onChanged:
                                _saving || widget.onSetSlip == null
                                    ? null
                                    : _setSlip,
                          ),
                      ],
                    ),
          ),
        ),
      ),
    );
  }
}

class _NoteCameraScreen extends StatefulWidget {
  const _NoteCameraScreen();

  @override
  State<_NoteCameraScreen> createState() => _NoteCameraScreenState();
}

class _NoteCameraScreenState extends State<_NoteCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _initializing = false;
  bool _takingPicture = false;
  bool _active = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    if (_initializing || !_active || _cameraController != null) return;
    _initializing = true;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('No cameras available');
      final camera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted || !_active) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = l10n(context).noteImageError);
    } finally {
      _initializing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _active = true;
      _initializeCamera();
    } else {
      _active = false;
      final controller = _cameraController;
      _cameraController = null;
      if (controller != null) unawaited(controller.dispose());
    }
  }

  Future<void> _takePicture() async {
    final controller = _cameraController;
    if (controller == null || _takingPicture || !controller.value.isInitialized) {
      return;
    }
    setState(() => _takingPicture = true);
    try {
      final picture = await controller.takePicture();
      if (mounted) Navigator.of(context).pop(picture);
    } catch (_) {
      if (mounted) setState(() => _error = l10n(context).noteImageError);
    } finally {
      if (mounted) setState(() => _takingPicture = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _cameraController;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (controller != null && controller.value.isInitialized)
              CameraPreview(controller)
            else if (_error == null)
              const Center(child: CircularProgressIndicator())
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            Positioned(
              bottom: 20,
              left: 0,
              right: 0,
              child: Row(
                children: [
                  Expanded(
                    child: Center(
                      child: IconButton.filled(
                        tooltip: l10n(context).cancel,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                        iconSize: 24,
                        padding: const EdgeInsets.all(14),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  IconButton.filled(
                    onPressed:
                        controller == null || _takingPicture
                            ? null
                            : _takePicture,
                    icon: const Icon(Icons.camera_alt_rounded),
                    iconSize: 32,
                    padding: const EdgeInsets.all(18),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    ),
                  ),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteImageViewer extends StatefulWidget {
  const _NoteImageViewer({
    required this.imageProvider,
    required this.closeLabel,
    required this.errorLabel,
  });

  final ImageProvider<Object> imageProvider;
  final String closeLabel;
  final String errorLabel;

  @override
  State<_NoteImageViewer> createState() => _NoteImageViewerState();
}

class _NoteImageViewerState extends State<_NoteImageViewer> {
  ImageStream? _imageStream;
  ImageInfo? _imageInfo;
  Object? _imageError;

  late final ImageStreamListener _imageListener = ImageStreamListener(
    _handleImageFrame,
    onError: (Object error, StackTrace? stackTrace) {
      if (mounted) setState(() => _imageError = error);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = widget.imageProvider.resolve(
      createLocalImageConfiguration(context),
    );
    if (_imageStream?.key == stream.key) return;
    _imageStream?.removeListener(_imageListener);
    _imageStream = stream;
    stream.addListener(_imageListener);
  }

  void _handleImageFrame(ImageInfo imageInfo, bool synchronousCall) {
    if (!mounted) return;
    setState(() {
      _imageInfo?.dispose();
      _imageInfo = imageInfo;
      _imageError = null;
    });
  }

  @override
  void dispose() {
    _imageStream?.removeListener(_imageListener);
    _imageInfo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final imageInfo = _imageInfo;
        final fittedSize =
            imageInfo == null
                ? null
                : applyBoxFit(
                  BoxFit.contain,
                  Size(
                    imageInfo.image.width.toDouble(),
                    imageInfo.image.height.toDouble(),
                  ),
                  constraints.biggest,
                ).destination;
        final horizontalInset =
            fittedSize == null
                ? 0.0
                : (constraints.maxWidth - fittedSize.width) / 2;
        final verticalInset =
            fittedSize == null
                ? 0.0
                : (constraints.maxHeight - fittedSize.height) / 2;
        Widget dismissArea() => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: const ColoredBox(color: Colors.transparent),
        );
        return Stack(
          children: [
            if (imageInfo != null && fittedSize != null) ...[
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    child: Image(
                      image: widget.imageProvider,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              if (verticalInset > 0) ...[
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: verticalInset,
                  child: dismissArea(),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: verticalInset,
                  child: dismissArea(),
                ),
              ],
              if (horizontalInset > 0) ...[
                Positioned(
                  left: 0,
                  top: verticalInset,
                  bottom: verticalInset,
                  width: horizontalInset,
                  child: dismissArea(),
                ),
                Positioned(
                  right: 0,
                  top: verticalInset,
                  bottom: verticalInset,
                  width: horizontalInset,
                  child: dismissArea(),
                ),
              ],
            ] else if (_imageError == null) ...[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
            ] else
              Center(
                child: Text(
                  widget.errorLabel,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                tooltip: widget.closeLabel,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
                color: Colors.white,
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _NoteCalendar extends StatelessWidget {
  const _NoteCalendar({required this.initialDate, required this.onDateChanged});

  final DateTime initialDate;
  final ValueChanged<DateTime> onDateChanged;

  @override
  Widget build(BuildContext context) {
    final firstDate = DateTime(1900);
    final today = DateUtils.dateOnly(DateTime.now());
    final day = DateUtils.dateOnly(initialDate);
    return CalendarDatePicker(
      initialDate: day.isBefore(firstDate) || day.isAfter(today) ? today : day,
      firstDate: firstDate,
      lastDate: today,
      onDateChanged: onDateChanged,
    );
  }
}
