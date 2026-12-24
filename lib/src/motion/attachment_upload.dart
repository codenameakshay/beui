import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_dashed_border.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import 'file_upload.dart' show beuiFormatBytes, beuiFormatDigits;
import 'upload_acquisition.dart' show pickUploadFiles, uploadDropTarget;
import 'upload_acquisition_capability.dart'
    show UploadFileCapability, UploadPickerOperation;
import 'upload_file.dart' show BeuiUploadFile;
import 'tooltip.dart';

// ---------------------------------------------------------------------------
// Timings — ported verbatim from the source module constants.
// ---------------------------------------------------------------------------

/// Source `ITEM_TRANSITION` — `{ duration: 0.2, ease: EASE_OUT }`.
const _itemTransition = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);

/// Source `DEFAULT_MAX_FILE_SIZE` — `500 * 1024 * 1024`.
const _defaultMaxFileSize = 500 * 1024 * 1024;

/// Source `UPLOAD_PROGRESS_MS`.
const _uploadProgress = Duration(milliseconds: 900);

/// Source `UPLOAD_COMPLETE_HOLD_MS`.
const _uploadCompleteHold = Duration(milliseconds: 1000);

/// Source `REMOVE_PENDING_MS`.
const _removePending = Duration(milliseconds: 420);

/// The source shortens both lifecycle waits to 140ms under reduced motion.
const _reducedLifecycle = Duration(milliseconds: 140);

/// Source `arrivalDelay` step — `Math.min(max(arrivalIndex, 0), 5) * 0.055`.
const _arrivalStagger = Duration(milliseconds: 55);

/// Source `WAVEFORM_BARS` heights, in order.
const _waveformBars = <double>[
  18, 31, 24, 39, 30, 43, 27, 18, 9, 29, 38, 24, 34, 18, 26, 37, 21, 14, //
  7, 11, 22, 35, 18, 26, 41, 29, 17, 33,
];

/// The waveform pulse cycle (source `duration: 0.55` with `repeat: Infinity`).
const _waveformCycle = Duration(milliseconds: 550);

/// Per-bar stagger inside the waveform pulse (source `delay: index * 0.018`).
const _waveformBarStagger = 0.018;

/// English strings for [BeuiAttachmentUpload]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `attachmentUpload`, the same keys as the source's
/// `attachmentUploadMessages`. `{name}` fills the per-attachment labels,
/// `{count}` and `{max}` fill `limitDescription`, `{size}` fills `description`.
const Map<String, String> beuiAttachmentUploadMessages = {
  'title': 'Drag and drop or browse files',
  'description': 'Maximum {size} file size',
  'attachments': 'Attachments',
  'input': 'Upload attachments',
  'limitTitle': 'Attachment limit reached',
  'limitDescription': '{count} of {max} attachments added',
  'uploading': 'Uploading {name}',
  'uploadComplete': 'Upload complete',
  'uploadCompleteFor': 'Upload complete for {name}',
  'removingAttachment': 'Removing attachment',
  'removing': 'Removing {name}',
  'uploadFailed': 'Upload failed',
  'uploadFailedFor': 'Upload failed for {name}',
  'retryUpload': 'Retry upload',
  'retry': 'Retry {name}',
  'removeAttachment': 'Remove attachment',
  'remove': 'Remove {name}',
  'clickToPreview': 'Click to preview',
  'preview': 'Preview {name}',
  'previewOf': 'Preview of {name}',
  'closePreview': 'Close image preview',
  'play': 'Play {name}',
  'pause': 'Pause {name}',
  'open': 'Open {name}',
  'web': 'Web',
};

/// Tailwind `shadow-xl`: `0 20px 25px -5px` and `0 8px 10px -6px`, both black at
/// 10%. Blur B maps to Flutter `blurRadius` (B/2 − 0.5) / 0.57735.
const List<BoxShadow> _attachmentShadowXl = [
  BoxShadow(
    color: Color(0x1A000000),
    offset: Offset(0, 20),
    blurRadius: 20.78,
    spreadRadius: -5,
  ),
  BoxShadow(
    color: Color(0x1A000000),
    offset: Offset(0, 8),
    blurRadius: 7.79,
    spreadRadius: -6,
  ),
];

/// Tailwind `shadow-2xl`: `0 25px 50px -12px` at 25%.
const List<BoxShadow> _attachmentShadow2xl = [
  BoxShadow(
    color: Color(0x40000000),
    offset: Offset(0, 25),
    blurRadius: 42.43,
    spreadRadius: -12,
  ),
];

// ---------------------------------------------------------------------------
// Public data model
// ---------------------------------------------------------------------------

/// What an attachment *is* (source `AttachmentUploadKind`).
///
/// The kind drives the row layout: [audio] renders the scrubber + waveform,
/// [image] renders a tappable thumbnail, [link] renders the "Web" label plus an
/// open affordance, and [file] renders the plain name/size row.
enum BeuiAttachmentKind {
  /// A generic file — paperclip glyph, name + size.
  file,

  /// A web link — link glyph, "Web" label, optional open action.
  link,

  /// An image — thumbnail with a shared-layout preview overlay.
  image,

  /// An audio clip — waveform, elapsed/total time and a play/pause toggle.
  audio,
}

/// Why a candidate attachment was turned away (source `AttachmentRejectReason`).
enum BeuiAttachmentRejectReason {
  /// The candidate's [BeuiAttachmentUploadItem.size] exceeded `maxFileSize`.
  tooLarge,

  /// The workspace was already at (or would exceed) `maxFiles`.
  maxFiles,
}

/// Per-row upload state (source `AttachmentUploadStatus`).
enum BeuiAttachmentStatus {
  /// Settled — the row shows its remove affordance.
  idle,

  /// In flight — the emerald progress wash sweeps and the action slot is blank.
  uploading,

  /// Finished — the action slot shows a check.
  complete,

  /// Failed — the row tints destructive and offers retry.
  failed,
}

/// One attachment row (source `AttachmentUploadItem`).
///
/// File-backed rows retain a plugin-neutral lazy capability in [file], while
/// the displayed image remains a framework-native [ImageProvider] in [preview].
/// [href] stays an opaque string the consumer opens via
/// [BeuiAttachmentUpload.onOpenLink].
@immutable
class BeuiAttachmentUploadItem {
  /// Creates an attachment row.
  const BeuiAttachmentUploadItem({
    required this.id,
    required this.name,
    this.kind = BeuiAttachmentKind.file,
    this.size,
    this.href,
    this.preview,
    this.currentTime,
    this.duration,
    this.status = BeuiAttachmentStatus.idle,
    this.progress,
    this.error,
    this.file,
  }) : assert(
         progress == null || (progress >= 0 && progress <= 1),
         'progress is a 0-1 fraction.',
       );

  /// Stable identity — drives row keying, the arrival stagger and removal.
  final String id;

  /// Display name. Also the spoken name in every row action's semantics label.
  final String name;

  /// What kind of attachment this is; picks the row layout and glyph.
  final BeuiAttachmentKind kind;

  /// Size in bytes. `null` renders no size label; also the value gated against
  /// [BeuiAttachmentUpload.maxFileSize] when the row is added through the
  /// controller.
  final int? size;

  /// Target of a [BeuiAttachmentKind.link] row. Opening it is the consumer's
  /// job — see [BeuiAttachmentUpload.onOpenLink].
  final String? href;

  /// Bitmap for a [BeuiAttachmentKind.image] row (thumbnail, hover preview and
  /// the full-screen overlay). `null` falls back to a static image glyph, the
  /// port of the source's missing-`src` branch.
  final ImageProvider? preview;

  /// Playhead position of a [BeuiAttachmentKind.audio] row (source
  /// `currentTime`, seconds → [Duration]).
  final Duration? currentTime;

  /// Total length of a [BeuiAttachmentKind.audio] row (source `duration`).
  final Duration? duration;

  /// Row status.
  final BeuiAttachmentStatus status;

  /// Real upload progress as a 0-1 fraction, when the consumer knows it.
  ///
  /// Without this the wash was a fixed 900ms animation with no relationship to
  /// the actual transfer: a 2MB file and a 200MB file filled the bar at exactly
  /// the same rate, and the simulation raced the consumer's own `status` — the
  /// bar could sit full while the row was still uploading, or still be crawling
  /// when it had already finished. Set it and the wash tracks the transfer;
  /// leave it null and the timed simulation stays as the fallback.
  final double? progress;

  /// Failure note shown under the name when [status] is
  /// [BeuiAttachmentStatus.failed]. Falls back to "Upload failed".
  final String? error;

  /// The selected file's lazy, repeatable content capability.
  final BeuiUploadFile? file;

  /// Copy with fields replaced (`clearError` drops the failure note).
  BeuiAttachmentUploadItem copyWith({
    String? name,
    BeuiAttachmentKind? kind,
    int? size,
    String? href,
    ImageProvider? preview,
    Duration? currentTime,
    Duration? duration,
    BeuiAttachmentStatus? status,
    double? progress,
    String? error,
    BeuiUploadFile? file,
    bool clearError = false,
  }) => BeuiAttachmentUploadItem(
    id: id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    size: size ?? this.size,
    href: href ?? this.href,
    preview: preview ?? this.preview,
    currentTime: currentTime ?? this.currentTime,
    duration: duration ?? this.duration,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    error: clearError ? null : (error ?? this.error),
    file: file ?? this.file,
  );
}

/// Imperative handle for feeding picked attachments into a
/// [BeuiAttachmentUpload].
///
/// **Why this exists.** The web source owns an `<input type="file">`, so its
/// add pipeline — the `maxFiles`/`maxFileSize` gate, the rejection callbacks,
/// the simulated upload lifecycle and the staggered row arrival — hangs off the
/// input's `onChange`. The Flutter port ships no picker (spec §7), but that
/// pipeline is the component's motion identity and must stay *inside* the
/// widget. So the boundary splits in two: [BeuiAttachmentUpload.onBrowse] fires
/// when the dropzone is activated (open your picker there), and [add] hands the
/// resulting metadata back so the widget runs the same gate and the same
/// arrival motion the source does.
///
/// ```dart
/// final controller = BeuiAttachmentUploadController();
/// // ...
/// BeuiAttachmentUpload(
///   controller: controller,
///   onBrowse: () async {
///     final picked = await myPicker();          // file_picker, image_picker, …
///     controller.add(picked.map(toAttachment)); // gate + lifecycle run here
///   },
/// )
/// ```
class BeuiAttachmentUploadController {
  _BeuiAttachmentUploadState? _state;

  /// Whether a [BeuiAttachmentUpload] is currently listening.
  bool get isAttached => _state != null;

  /// Offers [candidates] to the workspace.
  ///
  /// Runs the source's `addFiles` gate verbatim: candidates past the remaining
  /// [BeuiAttachmentUpload.maxFiles] slots are rejected with
  /// [BeuiAttachmentRejectReason.maxFiles], candidates over
  /// [BeuiAttachmentUpload.maxFileSize] with
  /// [BeuiAttachmentRejectReason.tooLarge], and whatever survives is appended,
  /// announced through [BeuiAttachmentUpload.onAttachmentsAdded], and run
  /// through the uploading → complete lifecycle. A no-op while unattached or
  /// while the widget is disabled.
  void add(Iterable<BeuiAttachmentUploadItem> candidates) =>
      _state?._addAttachments(candidates.toList(growable: false));
}

// ---------------------------------------------------------------------------
// Formatting helpers (source `formatBytes` / `formatDuration` / `formatMaxSize`)
// ---------------------------------------------------------------------------

/// Source `formatBytes`, on top of the shared [beuiFormatBytes]: this call
/// site shows no size chip at all for an absent/zero size, rather than
/// `beuiFormatBytes`'s `'0 B'`.
String? _formatBytes(int? bytes, [BeuiNumberFormatter? formatNumber]) =>
    bytes == null || bytes <= 0
    ? null
    : beuiFormatBytes(bytes, formatNumber: formatNumber);

/// Source `formatDuration` — `m:ss`, clamped at zero.
String _formatDuration(Duration? value) {
  final seconds = math.max(0, (value ?? Duration.zero).inSeconds);
  final minutes = seconds ~/ 60;
  return '$minutes:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Source `formatMaxSize` — MB, dropping a trailing `.0`. The number goes
/// through the app's formatter; the unit stays `MB`.
String _formatMaxSize(int bytes, [BeuiNumberFormatter? formatNumber]) {
  final megabytes = bytes / (1024 * 1024);
  final whole = megabytes == megabytes.roundToDouble();
  final text = beuiFormatDigits(megabytes, whole ? 0 : 1, formatNumber);
  return '$text MB';
}

/// Source `AttachmentIcon`.
IconData _kindIcon(BeuiAttachmentKind kind) => switch (kind) {
  BeuiAttachmentKind.link => LucideIcons.link,
  BeuiAttachmentKind.image => LucideIcons.file_image,
  BeuiAttachmentKind.audio => LucideIcons.mic,
  BeuiAttachmentKind.file => LucideIcons.paperclip,
};

// ---------------------------------------------------------------------------
// The widget
// ---------------------------------------------------------------------------

/// A mixed attachment workspace — files, links, images and audio in one list —
/// with a dropzone, staggered row arrival, per-row upload wash, retry, pending
/// removal, an audio waveform with a play/pause toggle, and a shared-layout
/// image preview. The Flutter port of beUI's `AttachmentUpload` block (the
/// second of the two patterns on `blocks/file-upload`; the first is
/// [BeuiFileUpload](../motion/file_upload.dart)).
///
/// File selection and supported desktop/web drops use private platform
/// adapters. The widget retains its existing controller and state ownership;
/// [onBrowse] remains an exclusive custom-picker override. Opening a link row
/// remains the consumer's job through [onOpenLink].
class BeuiAttachmentUpload extends StatefulWidget {
  /// Creates an attachment workspace.
  const BeuiAttachmentUpload({
    this.value,
    this.defaultValue = const [],
    this.onValueChange,
    this.controller,
    this.onBrowse,
    this.onAttachmentsAdded,
    this.onAttachmentsRejected,
    this.onFilesAdded,
    this.onFilesRejected,
    this.onAcquisitionError,
    this.onRemove,
    this.onRetry,
    this.onOpenLink,
    this.playingId,
    this.onAudioToggle,
    this.onSeek,
    this.onCancel,
    this.maxFiles = 12,
    this.maxFileSize = _defaultMaxFileSize,
    this.accept,
    this.multiple = true,
    this.enableDrop = true,
    this.disabled = false,
    this.dragging = false,
    this.title,
    this.description,
    this.attachmentsLabel,
    this.labels,
    super.key,
  });

  /// Controlled attachment list; `null` for uncontrolled with [defaultValue].
  final List<BeuiAttachmentUploadItem>? value;

  /// Initial attachment list when uncontrolled.
  final List<BeuiAttachmentUploadItem> defaultValue;

  /// Fires with the list the widget wants after an add or a removal.
  final ValueChanged<List<BeuiAttachmentUploadItem>>? onValueChange;

  /// Imperative handle used to feed picked attachments in — see
  /// [BeuiAttachmentUploadController].
  final BeuiAttachmentUploadController? controller;

  /// Exclusively overrides built-in picker activation (tap, Enter or Space).
  /// Open your picker here, then call [BeuiAttachmentUploadController.add].
  final VoidCallback? onBrowse;

  /// Fires with the candidates that cleared the gate (source `onFilesAdded`,
  /// minus its web-only `File[]` argument).
  final ValueChanged<List<BeuiAttachmentUploadItem>>? onAttachmentsAdded;

  /// Fires with the candidates that were turned away and why (source
  /// `onFilesRejected`). May fire twice for one [BeuiAttachmentUploadController.add]
  /// — once for oversized candidates, once for the ones past the count limit.
  final void Function(
    List<BeuiAttachmentUploadItem> rejected,
    BeuiAttachmentRejectReason reason,
  )?
  onAttachmentsRejected;

  /// Fires after [onValueChange] and [onAttachmentsAdded] for accepted files.
  final void Function(
    List<BeuiAttachmentUploadItem> items,
    List<BeuiUploadFile> files,
  )?
  onFilesAdded;

  /// Fires after the matching [onAttachmentsRejected] callback for each raw
  /// file rejection group.
  final void Function(
    List<BeuiUploadFile> files,
    BeuiAttachmentRejectReason reason,
  )?
  onFilesRejected;

  /// Reports picker or drop acquisition failures independently of consumer
  /// callback failures.
  final void Function(Object error, StackTrace stackTrace)? onAcquisitionError;

  /// Fires with an audio row and the position the user scrubbed to.
  ///
  /// The waveform is documented as a scrubber but was decoration: it lit the
  /// bars left of the playhead and accepted no input at all. Wire this and it
  /// becomes seekable by tap and drag, with arrow-key and screen-reader support
  /// through a slider role. Leave it null and the waveform stays the read-only
  /// meter it was.
  final void Function(BeuiAttachmentUploadItem item, Duration position)? onSeek;

  /// Fires when an in-flight upload is cancelled, as distinct from removing a
  /// row that has already settled.
  ///
  /// While a row was uploading its action slot went blank, so a mistaken 200MB
  /// attachment could not be stopped — the only way out was to wait for it to
  /// finish and then delete it. Wire this and the slot holds a cancel control
  /// for the whole transfer.
  final ValueChanged<BeuiAttachmentUploadItem>? onCancel;

  /// Fires with the row once its pending-removal spinner has run out and the
  /// row has actually left the list.
  final ValueChanged<BeuiAttachmentUploadItem>? onRemove;

  /// Fires when a failed row's retry button is pressed. Non-null is also what
  /// makes a failed row *retryable* — leave it null and failures render as a
  /// static alert glyph (source `retryable`). The widget does not mutate the
  /// row; flip its [BeuiAttachmentUploadItem.status] yourself.
  final ValueChanged<BeuiAttachmentUploadItem>? onRetry;

  /// Fires when a link row's open affordance is pressed. The affordance only
  /// renders when this is non-null and the row carries an
  /// [BeuiAttachmentUploadItem.href].
  final ValueChanged<BeuiAttachmentUploadItem>? onOpenLink;

  /// Id of the audio row currently playing (controlled-only, as in source).
  final String? playingId;

  /// Fires when an audio row's play/pause button is pressed.
  final ValueChanged<BeuiAttachmentUploadItem>? onAudioToggle;

  /// Attachment cap. Reaching it disables the dropzone and swaps its copy.
  final int maxFiles;

  /// Per-attachment byte ceiling used by the add gate.
  final int maxFileSize;

  /// Optional chooser hint. Drops are not filtered by this value.
  final String? accept;

  /// Whether the picker may return multiple files.
  final bool multiple;

  /// Enables desktop and web drop acquisition. Mobile remains tap-to-pick.
  final bool enableDrop;

  /// Disables the dropzone and the add pipeline.
  final bool disabled;

  /// Whether an external drag is currently hovering the dropzone.
  ///
  /// This can compose with the built-in desktop/web drop target. The glyph lifts
  /// and swells, the dashed frame goes solid-foreground and the shell scales to
  /// 1.006.
  final bool dragging;

  /// Dropzone headline. Defaults to 'Drag and drop or browse files'.
  final String? title;

  /// Dropzone byline. Defaults to `Maximum <maxFileSize> file size`.
  final String? description;

  /// Heading above the attachment list. Defaults to 'Attachments'.
  final String? attachmentsLabel;

  /// Overrides any built-in string. `{name}` fills the per-attachment labels;
  /// `{count}` and `{max}` fill `limitDescription`; `{size}` fills
  /// `description`. Wins over `BeuiLocaleProvider`.
  final Map<String, String>? labels;

  @override
  State<BeuiAttachmentUpload> createState() => _BeuiAttachmentUploadState();
}

/// One row's presence entry — the port of the source's `AnimatePresence` child
/// bookkeeping (same shape the sibling `BeuiFileUpload` uses).
class _RowEntry {
  _RowEntry(this.item);

  BeuiAttachmentUploadItem item;
  BeuiAttachmentUploadItem? displayItem;
  bool exiting = false;
}

const _automaticPreviewByteLimit = 8 * 1024 * 1024;

enum _FilePreviewState { queued, reading, complete, skipped, failed, cancelled }

class _FilePreviewLoad {
  _FilePreviewLoad(this.file, this.generation, this.state);

  final BeuiUploadFile file;
  final int generation;
  _FilePreviewState state;
  ImageProvider? provider;
  StreamIterator<List<int>>? iterator;
  Future<void>? iteratorCleanup;
}

class _BeuiAttachmentUploadState extends State<BeuiAttachmentUpload> {
  late List<BeuiAttachmentUploadItem> _internal = List.of(widget.defaultValue);
  final List<_RowEntry> _entries = [];

  /// Insertion-ordered, so `indexOf` reproduces the source's
  /// `Array.from(uploadingIds).indexOf(id)` arrival index.
  final Set<String> _uploadingIds = <String>{};
  final Set<String> _completeIds = <String>{};
  final Set<String> _removingIds = <String>{};
  final Set<Timer> _timers = <Timer>{};
  final Map<String, _FilePreviewLoad> _filePreviewLoads = {};
  _FilePreviewLoad? _activeFilePreview;
  int _filePreviewGeneration = 0;
  bool _filePreviewDisposing = false;
  UploadPickerOperation? _pickerOperation;
  int _acquisitionGeneration = 0;
  bool _dropDragging = false;

  /// The row whose image the overlay shows. Kept set while the overlay plays
  /// its exit so the layer still has something to render; [_previewOpen] is the
  /// declarative `open` BeuiOverlay reads.
  BeuiAttachmentUploadItem? _previewItem;
  Rect? _previewOrigin;
  bool _previewOpen = false;

  List<BeuiAttachmentUploadItem> get _items => widget.value ?? _internal;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _sync();
  }

  @override
  void didUpdateWidget(BeuiAttachmentUpload oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A controlled `value` going back to null hands the list back to the
    // uncontrolled state, which starts again from `defaultValue`. Rows the
    // controlled list had are no longer in it, so they animate out.
    if (oldWidget.value != null && widget.value == null) {
      _internal = List.of(widget.defaultValue);
    }
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._state == this) {
        oldWidget.controller!._state = null;
      }
      widget.controller?._state = this;
    }
    if ((widget.disabled && !oldWidget.disabled) ||
        (oldWidget.onBrowse == null && widget.onBrowse != null)) {
      _cancelAcquisition();
    }
    _sync();
  }

  @override
  void dispose() {
    _cancelAcquisition();
    _filePreviewDisposing = true;
    for (final load in _filePreviewLoads.values) {
      _cancelFilePreview(load);
    }
    if (widget.controller?._state == this) widget.controller!._state = null;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }

  void _schedule(Duration delay, VoidCallback callback) {
    late final Timer timer;
    timer = Timer(delay, () {
      _timers.remove(timer);
      if (mounted) callback();
    });
    _timers.add(timer);
  }

  void _setItems(List<BeuiAttachmentUploadItem> next) {
    if (widget.value == null) {
      setState(() => _internal = next);
    } else {
      setState(() {});
    }
    // Mirror the new list into row entries here (the only mutation path for
    // uncontrolled state, which never triggers didUpdateWidget); the
    // controlled path re-syncs when the parent feeds the value back.
    _sync();
    widget.onValueChange?.call(next);
  }

  /// Mirrors [_items] into row entries; vanished rows animate out before
  /// unmounting (the `AnimatePresence` contract), and a preview whose row is
  /// gone closes itself (source's `previewItem` effect).
  void _sync() {
    final byId = {for (final item in _items) item.id: item};
    for (final entry in _filePreviewLoads.entries.toList()) {
      final item = byId[entry.key];
      if (item == null ||
          item.preview != null ||
          item.kind != BeuiAttachmentKind.image ||
          !identical(item.file, entry.value.file)) {
        _clearFilePreview(entry.key);
      }
    }
    final known = {for (final entry in _entries) entry.item.id};
    for (final entry in _entries) {
      final match = byId[entry.item.id];
      if (match != null) {
        entry
          ..item = match
          ..displayItem = _withFilePreview(match)
          ..exiting = false;
      } else {
        entry.exiting = true;
      }
    }
    for (final item in _items) {
      if (!known.contains(item.id)) {
        _entries.add(_RowEntry(item)..displayItem = _withFilePreview(item));
      }
    }
    final preview = _previewItem;
    if (preview != null) {
      final current = byId[preview.id];
      final generatedPreview =
          current != null &&
          current.preview == null &&
          current.file != null &&
          identical(current.file, preview.file);
      if (current == null ||
          !identical(current.file, preview.file) ||
          (!generatedPreview && current.preview != preview.preview)) {
        _previewOpen = false;
      }
    }
  }

  BeuiAttachmentUploadItem _withFilePreview(BeuiAttachmentUploadItem item) {
    final file = item.file;
    if (item.kind != BeuiAttachmentKind.image || file == null) return item;
    if (item.preview != null) {
      _clearFilePreview(item.id);
      return item;
    }

    var load = _filePreviewLoads[item.id];
    if (load == null || !identical(load.file, file)) {
      _clearFilePreview(item.id);
      final state = file.size > _automaticPreviewByteLimit
          ? _FilePreviewState.skipped
          : _FilePreviewState.queued;
      load = _FilePreviewLoad(file, ++_filePreviewGeneration, state);
      _filePreviewLoads[item.id] = load;
      _startNextFilePreview();
    }
    return load.provider == null ? item : item.copyWith(preview: load.provider);
  }

  bool _isCurrentFilePreview(String id, _FilePreviewLoad load) =>
      mounted &&
      identical(_filePreviewLoads[id], load) &&
      _filePreviewLoads[id]?.generation == load.generation &&
      _items.any(
        (item) =>
            item.id == id &&
            item.preview == null &&
            item.kind == BeuiAttachmentKind.image &&
            identical(item.file, load.file),
      );

  Future<void> _readFilePreview(String id, _FilePreviewLoad load) async {
    final retained = BytesBuilder(copy: false);
    StreamIterator<List<int>>? iterator;
    var overflow = false;
    try {
      final activeIterator = StreamIterator<List<int>>(load.file.openRead());
      iterator = activeIterator;
      load.iterator = activeIterator;
      while (await activeIterator.moveNext()) {
        if (!_isCurrentFilePreview(id, load) ||
            load.state != _FilePreviewState.reading) {
          return;
        }
        final chunk = activeIterator.current;
        if (chunk.length > _automaticPreviewByteLimit - retained.length) {
          overflow = true;
          load.state = _FilePreviewState.skipped;
          await _cleanupFilePreviewIterator(load, activeIterator);
          return;
        }
        retained.add(chunk);
      }
    } catch (error, stackTrace) {
      if (_isCurrentFilePreview(id, load) &&
          load.state == _FilePreviewState.reading) {
        load.state = _FilePreviewState.failed;
        widget.onAcquisitionError?.call(error, stackTrace);
      }
    } finally {
      if (iterator != null && load.state != _FilePreviewState.complete) {
        await _cleanupFilePreviewIterator(load, iterator);
      }
      if (iterator != null && identical(load.iterator, iterator)) {
        load.iterator = null;
      }
      if (!overflow && load.state == _FilePreviewState.reading) {
        load.state = _FilePreviewState.complete;
      }
      if (identical(_activeFilePreview, load)) _activeFilePreview = null;
      _startNextFilePreview();
    }
    if (overflow ||
        load.state != _FilePreviewState.complete ||
        !_isCurrentFilePreview(id, load)) {
      return;
    }
    final provider = ResizeImage(
      MemoryImage(retained.takeBytes()),
      width: 1024,
      height: 1024,
      policy: ResizeImagePolicy.fit,
    );
    setState(() {
      load.provider = provider;
      for (final entry in _entries) {
        if (entry.item.id == id) {
          entry.displayItem = _withFilePreview(entry.item);
          break;
        }
      }
    });
  }

  void _startNextFilePreview() {
    if (_filePreviewDisposing || _activeFilePreview != null) {
      return;
    }
    for (final entry in _filePreviewLoads.entries) {
      final load = entry.value;
      if (load.state != _FilePreviewState.queued) continue;
      load.state = _FilePreviewState.reading;
      _activeFilePreview = load;
      unawaited(_readFilePreview(entry.key, load));
      return;
    }
  }

  Future<void> _cleanupFilePreviewIterator(
    _FilePreviewLoad load,
    StreamIterator<List<int>> iterator,
  ) {
    final existing = load.iteratorCleanup;
    if (existing != null) return existing;
    return load.iteratorCleanup = iterator.cancel().catchError((Object _) {});
  }

  void _cancelFilePreview(_FilePreviewLoad load) {
    if (load.state != _FilePreviewState.cancelled) {
      load.state = _FilePreviewState.cancelled;
    }
    final iterator = load.iterator;
    if (iterator != null) {
      unawaited(_cleanupFilePreviewIterator(load, iterator));
    }
    final provider = load.provider;
    if (provider != null) {
      PaintingBinding.instance.imageCache.evict(provider, includeLive: true);
    }
  }

  void _clearFilePreview(String id) {
    final load = _filePreviewLoads.remove(id);
    if (load != null) _cancelFilePreview(load);
  }

  // -- source `addFiles` ------------------------------------------------------

  void _addAttachments(
    List<BeuiAttachmentUploadItem> incoming, {
    bool respectMultiple = false,
  }) {
    if (widget.disabled || incoming.isEmpty) return;

    final items = _items;
    final availableSlots = math.max(0, widget.maxFiles - items.length);
    if (availableSlots == 0) {
      widget.onAttachmentsRejected?.call(
        incoming,
        BeuiAttachmentRejectReason.maxFiles,
      );
      _notifyFilesRejected(incoming, BeuiAttachmentRejectReason.maxFiles);
      return;
    }

    final selectedLimit = respectMultiple && !widget.multiple
        ? math.min(1, availableSlots)
        : availableSlots;
    final selected = incoming.take(selectedLimit).toList();
    final oversized = <BeuiAttachmentUploadItem>[];
    final accepted = <BeuiAttachmentUploadItem>[];
    for (final candidate in selected) {
      if ((candidate.size ?? 0) > widget.maxFileSize) {
        oversized.add(candidate);
      } else {
        accepted.add(candidate);
      }
    }

    if (oversized.isNotEmpty) {
      widget.onAttachmentsRejected?.call(
        oversized,
        BeuiAttachmentRejectReason.tooLarge,
      );
      _notifyFilesRejected(oversized, BeuiAttachmentRejectReason.tooLarge);
    }
    if (incoming.length > selectedLimit) {
      final rejected = incoming.sublist(selectedLimit);
      widget.onAttachmentsRejected?.call(
        rejected,
        BeuiAttachmentRejectReason.maxFiles,
      );
      _notifyFilesRejected(rejected, BeuiAttachmentRejectReason.maxFiles);
    }

    if (accepted.isEmpty) return;

    _setItems([...items, ...accepted]);
    final addedIds = accepted.map((item) => item.id).toList();
    setState(() => _uploadingIds.addAll(addedIds));
    final reduce = MediaQuery.disableAnimationsOf(context);
    _schedule(reduce ? _reducedLifecycle : _uploadProgress, () {
      // Only rows still in flight complete: a cancel or remove in the
      // meantime took the id out of _uploadingIds and must stay cancelled.
      final finished = addedIds.where(_uploadingIds.contains).toList();
      if (finished.isEmpty) return;
      setState(() {
        _uploadingIds.removeAll(finished);
        _completeIds.addAll(finished);
      });
      _schedule(_uploadCompleteHold, () {
        setState(() => _completeIds.removeAll(finished));
      });
    });
    widget.onAttachmentsAdded?.call(accepted);
    final fileItems = accepted.where((item) => item.file != null).toList();
    final files = _filesFor(fileItems);
    if (files.isNotEmpty) widget.onFilesAdded?.call(fileItems, files);
  }

  List<BeuiUploadFile> _filesFor(List<BeuiAttachmentUploadItem> items) =>
      items.map((item) => item.file).whereType<BeuiUploadFile>().toList();

  void _notifyFilesRejected(
    List<BeuiAttachmentUploadItem> items,
    BeuiAttachmentRejectReason reason,
  ) {
    final files = _filesFor(items);
    if (files.isNotEmpty) widget.onFilesRejected?.call(files, reason);
  }

  bool _isCurrentAcquisition(int generation) =>
      mounted && generation == _acquisitionGeneration && !widget.disabled;

  void _cancelAcquisition() {
    _acquisitionGeneration++;
    final operation = _pickerOperation;
    _pickerOperation = null;
    operation?.cancel();
  }

  void _activate() {
    if (widget.disabled || _items.length >= widget.maxFiles) return;
    final onBrowse = widget.onBrowse;
    if (onBrowse != null) {
      onBrowse();
      return;
    }
    _cancelAcquisition();

    final generation = ++_acquisitionGeneration;
    final operation = pickUploadFiles(
      accept: widget.accept,
      multiple: widget.multiple,
    );
    _pickerOperation = operation;
    unawaited(_finishPicker(operation, generation));
  }

  Future<void> _finishPicker(
    UploadPickerOperation operation,
    int generation,
  ) async {
    late final List<UploadFileCapability> files;
    try {
      files = await operation.result;
    } catch (error, stackTrace) {
      if (identical(_pickerOperation, operation)) _pickerOperation = null;
      if (_isCurrentAcquisition(generation)) {
        widget.onAcquisitionError?.call(error, stackTrace);
      }
      return;
    }
    if (identical(_pickerOperation, operation)) _pickerOperation = null;
    if (!_isCurrentAcquisition(generation) || files.isEmpty) return;
    _addAttachments(_itemsFromFiles(files), respectMultiple: true);
  }

  Future<void> _handleDrop(List<UploadFileCapability> files) async {
    if (!mounted || widget.disabled || !widget.enableDrop || files.isEmpty) {
      return;
    }
    _cancelAcquisition();
    final generation = _acquisitionGeneration;
    if (!_isCurrentAcquisition(generation)) return;
    _addAttachments(_itemsFromFiles(files), respectMultiple: true);
  }

  List<BeuiAttachmentUploadItem> _itemsFromFiles(
    List<UploadFileCapability> files,
  ) => [
    for (var index = 0; index < files.length; index++)
      _attachmentFromFile(files[index], index),
  ];

  BeuiAttachmentUploadItem _attachmentFromFile(
    UploadFileCapability file,
    int index,
  ) {
    final capability = BeuiUploadFile(
      name: file.name,
      size: file.size,
      mimeType: file.mimeType,
      readAsBytes: file.readBytes,
      openRead: file.openRead,
    );
    final mimeType = file.mimeType?.toLowerCase() ?? '';
    final kind = mimeType.startsWith('image/')
        ? BeuiAttachmentKind.image
        : mimeType.startsWith('audio/')
        ? BeuiAttachmentKind.audio
        : BeuiAttachmentKind.file;
    return BeuiAttachmentUploadItem(
      id: '${DateTime.now().microsecondsSinceEpoch}-$index-${file.name}',
      name: file.name,
      kind: kind,
      size: file.size,
      currentTime: kind == BeuiAttachmentKind.audio ? Duration.zero : null,
      duration: kind == BeuiAttachmentKind.audio ? Duration.zero : null,
      file: capability,
    );
  }

  // -- source `requestRemove` / `finalizeRemove` ------------------------------

  void _requestRemove(BeuiAttachmentUploadItem item) {
    if (_removingIds.contains(item.id)) return;
    setState(() => _removingIds.add(item.id));
    final reduce = MediaQuery.disableAnimationsOf(context);
    _schedule(reduce ? _reducedLifecycle : _removePending, () {
      _finalizeRemove(item);
      setState(() => _removingIds.remove(item.id));
    });
  }

  void _finalizeRemove(BeuiAttachmentUploadItem item) {
    if (_previewItem?.id == item.id) _previewOpen = false;
    _uploadingIds.remove(item.id);
    _completeIds.remove(item.id);
    _setItems([..._items]..removeWhere((entry) => entry.id == item.id));
    widget.onRemove?.call(item);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);

    final items = _items;
    final maxReached = items.length >= widget.maxFiles;
    final uploadOrder = _uploadingIds.toList();
    final acquisitionEnabled = !widget.disabled && !maxReached;
    final t = BeuiTranslator.of(
      context,
      'attachmentUpload',
      beuiAttachmentUploadMessages,
      widget.labels,
    );
    final formatNumber = BeuiLocaleProvider.maybeOf(context)?.formatNumber;
    final dropzone = _Dropzone(
      colors: colors,
      reduce: reduce,
      dragging: widget.dragging || _dropDragging,
      enabled: acquisitionEnabled,
      dimmed: widget.disabled || maxReached,
      title: maxReached ? t('limitTitle') : (widget.title ?? t('title')),
      description: maxReached
          ? t('limitDescription', {
              'count': items.length,
              'max': widget.maxFiles,
            })
          : (widget.description ??
                t('description', {
                  'size': _formatMaxSize(widget.maxFileSize, formatNumber),
                })),
      inputLabel: t('input'),
      onBrowse: _activate,
    );
    final acquisitionDropzone = uploadDropTarget(
      enabled: widget.enableDrop && acquisitionEnabled,
      child: dropzone,
      onDragChanged: (dragging) {
        if (mounted && _dropDragging != dragging) {
          setState(() => _dropDragging = dragging);
        }
      },
      onFilesDropped: _handleDrop,
      onAcquisitionError: (error) {
        if (mounted && !widget.disabled && widget.enableDrop) {
          widget.onAcquisitionError?.call(error, StackTrace.current);
        }
      },
    );

    final workspace = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        acquisitionDropzone,
        if (_entries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32), // mt-8
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    widget.attachmentsLabel ?? t('attachments'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500, // font-medium
                      color: colors.foreground,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 12), // mt-3
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8, // space-y-2
                    children: [
                      for (final entry in _entries)
                        _AttachmentRow(
                          key: ValueKey(entry.item.id),
                          item: entry.displayItem ?? entry.item,
                          colors: colors,
                          t: t,
                          reduce: reduce,
                          exiting: entry.exiting,
                          arrivalIndex: uploadOrder.indexOf(entry.item.id),
                          playing:
                              widget.playingId != null &&
                              widget.playingId == entry.item.id,
                          uploading:
                              _uploadingIds.contains(entry.item.id) ||
                              entry.item.status ==
                                  BeuiAttachmentStatus.uploading,
                          uploadComplete:
                              _completeIds.contains(entry.item.id) ||
                              entry.item.status ==
                                  BeuiAttachmentStatus.complete,
                          failed:
                              entry.item.status == BeuiAttachmentStatus.failed,
                          removing: _removingIds.contains(entry.item.id),
                          retryable: widget.onRetry != null,
                          onRemove: () => _requestRemove(entry.item),
                          onRetry: () => widget.onRetry?.call(entry.item),
                          onCancel: widget.onCancel == null
                              ? null
                              : () {
                                  // Stop the simulated lifecycle too, or the
                                  // row would still flip to "complete" after
                                  // the transfer the user just cancelled.
                                  _uploadingIds.remove(entry.item.id);
                                  _completeIds.remove(entry.item.id);
                                  widget.onCancel!(entry.item);
                                },
                          onSeek: widget.onSeek == null
                              ? null
                              : (position) =>
                                    widget.onSeek!(entry.item, position),
                          onAudioToggle: widget.onAudioToggle == null
                              ? null
                              : () => widget.onAudioToggle!(entry.item),
                          onOpenLink:
                              widget.onOpenLink == null ||
                                  entry.item.href == null
                              ? null
                              : () => widget.onOpenLink!(entry.item),
                          onPreview: entry.displayItem?.preview == null
                              ? null
                              : (originRect) => setState(() {
                                  _previewOrigin = originRect;
                                  _previewItem =
                                      entry.displayItem ?? entry.item;
                                  _previewOpen = true;
                                }),
                          onExited: () {
                            if (mounted) {
                              setState(() => _entries.remove(entry));
                              if (!_items.any(
                                (item) => item.id == entry.item.id,
                              )) {
                                _clearFilePreview(entry.item.id);
                              }
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    // The overlay stays in the tree whether or not a preview is open. Wrapping
    // the workspace only while a preview shows would re-parent every row on
    // open and close: their state and focus nodes would be rebuilt, and focus
    // could not return to the thumbnail that opened the preview.
    final preview = _previewItem;

    // Under the overlay the workspace shares a semantics boundary with the
    // overlay, which merged every row's label into the dropzone's. Making the
    // workspace its own explicit container keeps each row a node of its own.
    final boundedWorkspace = Semantics(
      container: true,
      explicitChildNodes: true,
      child: workspace,
    );

    // The source portals the preview through `createPortal(document.body)`;
    // repo-wide, floating surfaces go through BeuiOverlay (spec §6 "decide
    // once" — declarative open + onDismiss).
    return BeuiOverlay(
      open: _previewOpen,
      onDismiss: _closePreview,
      barrierColor: const Color(0x73000000), // bg-black/45
      // Static glass backdrop (`backdrop-blur-xl` = 24px) — the documented
      // glass exception to the ≤10px animated-blur cap.
      barrierBlur: reduce ? 0 : beuiBlurSigma(24),
      barrierLabel: t('closePreview'),
      // The source runs the backdrop and the panel on one 0.2s EASE_OUT
      // transition both ways, and 0.1s on entry under reduced motion.
      enterDuration: Duration(milliseconds: reduce ? 100 : 200),
      exitDuration: const Duration(milliseconds: 200),
      overlayBuilder: (context, animation, _) => preview == null
          ? const SizedBox.shrink()
          : _ImagePreviewLayer(
              item: preview,
              origin: _previewOrigin,
              colors: colors,
              reduce: reduce,
              animation: animation,
              open: _previewOpen,
              onClose: _closePreview,
              t: t,
            ),
      child: boundedWorkspace,
    );
  }

  void _closePreview() => setState(() => _previewOpen = false);
}

// ---------------------------------------------------------------------------
// Dropzone
// ---------------------------------------------------------------------------

class _Dropzone extends StatefulWidget {
  const _Dropzone({
    required this.colors,
    required this.reduce,
    required this.dragging,
    required this.enabled,
    required this.dimmed,
    required this.title,
    required this.description,
    required this.inputLabel,
    required this.onBrowse,
  });

  final BeuiColors colors;
  final bool reduce;
  final bool dragging;
  final bool enabled;
  final bool dimmed;
  final String title;
  final String description;

  /// The control's accessible name (source `aria-label` on the file input).
  final String inputLabel;
  final VoidCallback? onBrowse;

  @override
  State<_Dropzone> createState() => _DropzoneState();
}

class _DropzoneState extends State<_Dropzone> {
  bool _hovered = false;
  bool _focusVisible = false;
  bool _pressed = false;

  void _activate() {
    if (widget.enabled) widget.onBrowse?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final dragging = widget.dragging;

    // Inner dashed frame: `absolute inset-2 rounded-2xl border-dashed`.
    final frameColor = dragging
        ? colors.foreground.withValues(alpha: 0.65) // border-foreground/65
        : colors.mutedForeground.withValues(alpha: _hovered ? 0.45 : 0.25);

    // Glyph shell: y -4 / scale 1.08 while dragging (ITEM_TRANSITION).
    final glyph = SingleMotionBuilder(
      value: dragging && !widget.reduce ? 1.0 : 0.0,
      motion: _itemTransition,
      builder: (context, t, child) => Transform.translate(
        offset: Offset(0, -4 * t),
        child: Transform.scale(scale: 1 + 0.08 * t, child: child),
      ),
      child: Container(
        width: 44, // size-11
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // group-data-[dragging=true]:bg-primary, group-hover:bg-muted/80
          color: dragging
              ? colors.primary
              : colors.muted.withValues(
                  alpha: _hovered ? colors.muted.a * 0.8 : colors.muted.a,
                ),
          shape: BoxShape.circle, // rounded-full
        ),
        child: Icon(
          LucideIcons.upload,
          size: 18,
          color: dragging ? colors.primaryForeground : colors.foreground,
        ),
      ),
    );

    // The outer zone is `rounded-3xl bg-muted/65`, `hover:bg-muted/85` and
    // solid `bg-muted` while dragging.
    final zoneAlpha = dragging ? 1.0 : (_hovered ? 0.85 : 0.65);
    Widget zone = BeuiFocusRing(
      focused: _focusVisible,
      borderRadius: BorderRadius.circular(24), // rounded-3xl
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.muted.withValues(alpha: colors.muted.a * zoneAlpha),
          borderRadius: BorderRadius.circular(24), // rounded-3xl
        ),
        child: Padding(
          padding: const EdgeInsets.all(8), // p-2 → the dashed frame's inset
          child: CustomPaint(
            painter: BeuiDashedFramePainter(
              color: frameColor,
              radius: 16, // rounded-2xl
              fill: dragging
                  ? colors.muted.withValues(alpha: colors.muted.a * 0.2)
                  : colors.background,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: 192,
              ), // min-h-52 − p-2
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    glyph,
                    const SizedBox(height: 12), // mb-3
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500, // font-medium
                        letterSpacing: -0.14, // tracking-[-0.01em]
                        color: colors.foreground,
                      ),
                    ),
                    const SizedBox(height: 4), // mt-1
                    Text(
                      widget.description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        height: 20 / 12, // leading-5
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // animate scale 1.006 while dragging · whileTap 0.995, both SPRING_PRESS.
    // Reduce-gated target rather than NoMotion, so a press never freezes
    // mid-squish (spec §1).
    final pressTarget = widget.reduce
        ? 1.0
        : _pressed && widget.enabled
        ? 0.995
        : dragging
        ? 1.006
        : 1.0;
    zone = SingleMotionBuilder(
      value: pressTarget,
      from: 1,
      motion: beuiSpringPress,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: zone,
    );
    if (widget.dimmed) {
      zone = Opacity(opacity: 0.55, child: zone); // disabled:opacity-55
    }

    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.inputLabel,
      hint: '${widget.title}. ${widget.description}',
      child: BeuiFocusableDetector(
        enabled: widget.enabled,
        mouseCursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _focusVisible = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.enabled
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.enabled ? _activate : null,
          child: ExcludeSemantics(child: zone),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Row
// ---------------------------------------------------------------------------

/// The action slot's state (source `RowActionState`).
enum _RowActionState { idle, uploading, complete, failed, removing }

class _AttachmentRow extends StatefulWidget {
  const _AttachmentRow({
    required this.item,
    required this.colors,
    required this.t,
    required this.reduce,
    required this.exiting,
    required this.arrivalIndex,
    required this.playing,
    required this.uploading,
    required this.uploadComplete,
    required this.failed,
    required this.removing,
    required this.retryable,
    required this.onRemove,
    required this.onRetry,
    required this.onCancel,
    required this.onSeek,
    required this.onAudioToggle,
    required this.onOpenLink,
    required this.onPreview,
    required this.onExited,
    super.key,
  });

  final BeuiAttachmentUploadItem item;
  final BeuiColors colors;

  /// The component's translator; see [beuiAttachmentUploadMessages].
  final BeuiTranslator t;
  final bool reduce;
  final bool exiting;
  final int arrivalIndex;
  final bool playing;
  final bool uploading;
  final bool uploadComplete;
  final bool failed;
  final bool removing;
  final bool retryable;
  final VoidCallback onRemove;
  final VoidCallback onRetry;
  final VoidCallback? onCancel;
  final ValueChanged<Duration>? onSeek;
  final VoidCallback? onAudioToggle;
  final VoidCallback? onOpenLink;
  final ValueChanged<Rect>? onPreview;
  final VoidCallback onExited;

  @override
  State<_AttachmentRow> createState() => _AttachmentRowState();
}

/// Switches a row off as it leaves. Its buttons are still on screen while it
/// folds away, and a second press would report a second removal.
class _Leaving extends StatelessWidget {
  const _Leaving({required this.leaving, required this.child});

  final bool leaving;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: leaving,
    child: ExcludeFocus(
      excluding: leaving,
      child: ExcludeSemantics(excluding: leaving, child: child),
    ),
  );
}

class _AttachmentRowState extends State<_AttachmentRow> {
  final GlobalKey _thumbKey = GlobalKey();
  bool _entered = false;
  Timer? _arrivalTimer;

  /// True when this row arrived through the add pipeline — it gets the
  /// SPRING_LAYOUT entrance with the staggered delay rather than the plain
  /// 0.2s slide (source `arrivalIndex >= 0`).
  bool get _arrival => widget.arrivalIndex >= 0;

  @override
  void initState() {
    super.initState();
    final delay = _arrival && !widget.reduce
        ? _arrivalStagger * widget.arrivalIndex.clamp(0, 5)
        : Duration.zero;
    if (delay == Duration.zero) {
      _entered = true;
    } else {
      _arrivalTimer = Timer(delay, () {
        if (mounted) setState(() => _entered = true);
      });
    }
  }

  @override
  void dispose() {
    _arrivalTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.exiting || !_entered ? 0.0 : 1.0;

    // Position/scale + the list reflow ride the row transition: SPRING_LAYOUT
    // for arrivals, ITEM_TRANSITION otherwise (source `rowTransition`).
    final Motion travel = _arrival
        ? motionFor(
            context,
            beuiSpringLayout,
            isMovement: true,
            reducedFallback: _itemTransition,
          )
        : _itemTransition;
    // Opacity keeps its own 0.16s EASE_OUT clock on arrival (source's
    // `opacity` override) and is never dropped under reduced motion.
    final opacityMotion = CurvedMotion(
      Duration(milliseconds: _arrival && !widget.exiting ? 160 : 200),
      beuiEaseOut,
    );

    return SingleMotionBuilder(
      value: target,
      from: 0,
      motion: opacityMotion,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
      child: SingleMotionBuilder(
        value: target,
        from: 0,
        motion: travel,
        onAnimationStatusChanged: (status) {
          if (widget.exiting &&
              (status == AnimationStatus.completed ||
                  status == AnimationStatus.dismissed)) {
            widget.onExited();
          }
        },
        builder: (context, t, child) {
          final clamped = t.clamp(0.0, 1.0);
          Widget body = child!;
          if (!widget.reduce) {
            // initial y: -16 on arrival, 6 otherwise; exit y: -4.
            final dy = widget.exiting
                ? -4 * (1 - clamped)
                : (_arrival ? -16 : 6) * (1 - clamped);
            final scale = _arrival && !widget.exiting
                ? 0.985 + 0.015 * clamped
                : 1.0;
            body = Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(scale: scale, child: body),
            );
          }
          // Height collapse so neighbours reflow into the vacated slot — the
          // port of Framer's `layout` on the list item, which the source drops
          // outright under reduced motion (`layout={!reduce}`).
          return ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: widget.reduce ? 1 : clamped,
              child: body,
            ),
          );
        },
        child: _Leaving(
          leaving: widget.exiting,
          child: _RowBody(
            item: widget.item,
            colors: widget.colors,
            t: widget.t,
            reduce: widget.reduce,
            playing: widget.playing,
            uploading: widget.uploading,
            uploadComplete: widget.uploadComplete,
            failed: widget.failed,
            removing: widget.removing,
            retryable: widget.retryable,
            thumbKey: _thumbKey,
            onRemove: widget.onRemove,
            onRetry: widget.onRetry,
            onCancel: widget.onCancel,
            onSeek: widget.onSeek,
            onAudioToggle: widget.onAudioToggle,
            onOpenLink: widget.onOpenLink,
            onPreview: widget.onPreview == null
                ? null
                : () {
                    final box =
                        _thumbKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    final origin = box == null
                        ? Rect.zero
                        : box.localToGlobal(Offset.zero) & box.size;
                    widget.onPreview!(origin);
                  },
          ),
        ),
      ),
    );
  }
}

class _RowBody extends StatelessWidget {
  const _RowBody({
    required this.item,
    required this.colors,
    required this.t,
    required this.reduce,
    required this.playing,
    required this.uploading,
    required this.uploadComplete,
    required this.failed,
    required this.removing,
    required this.retryable,
    required this.thumbKey,
    required this.onRemove,
    required this.onRetry,
    required this.onCancel,
    required this.onSeek,
    required this.onAudioToggle,
    required this.onOpenLink,
    required this.onPreview,
  });

  final BeuiAttachmentUploadItem item;
  final BeuiColors colors;
  final BeuiTranslator t;
  final bool reduce;
  final bool playing;
  final bool uploading;
  final bool uploadComplete;
  final bool failed;
  final bool removing;
  final bool retryable;
  final GlobalKey thumbKey;
  final VoidCallback onRemove;
  final VoidCallback onRetry;
  final VoidCallback? onCancel;
  final ValueChanged<Duration>? onSeek;
  final VoidCallback? onAudioToggle;
  final VoidCallback? onOpenLink;
  final VoidCallback? onPreview;

  _RowActionState get _actionState => removing
      ? _RowActionState.removing
      : uploading
      ? _RowActionState.uploading
      : uploadComplete
      ? _RowActionState.complete
      : failed
      ? _RowActionState.failed
      : _RowActionState.idle;

  @override
  Widget build(BuildContext context) {
    final isDark = colors.brightness == Brightness.dark;
    final leading = item.kind == BeuiAttachmentKind.image
        ? _ImageThumbnail(
            key: thumbKey,
            item: item,
            colors: colors,
            reduce: reduce,
            onPreview: onPreview,
            t: t,
          )
        : SizedBox(
            width: 28, // size-7
            height: 28,
            child: Icon(
              _kindIcon(item.kind),
              size: 16,
              color: colors.mutedForeground,
            ),
          );

    // `self-stretch` inside a `min-h-14` row with `p-1`: 56 − 2×4 = 48.
    final inner = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        child: DecoratedBox(
          decoration: BoxDecoration(color: colors.background),
          child: Stack(
            // `items-center`: one line of text sits in the middle of the 48px.
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (failed)
                Positioned.fill(
                  child: ColoredBox(
                    color: colors.destructive.withValues(alpha: 0.1),
                  ),
                ),
              Positioned.fill(
                child: _UploadWash(
                  show: uploading || uploadComplete,
                  reduce: reduce,
                  // Non-null drives the fill directly; null keeps the timed
                  // simulation as the fallback.
                  progress: item.progress,
                  label: item.progress == null
                      ? t('uploading', {'name': item.name})
                      : '${t('uploading', {'name': item.name})}, '
                            '${(item.progress! * 100).round()}%',
                  // bg-emerald-400/25 · dark:bg-emerald-500/20
                  color: isDark
                      ? const Color(0x3310B981)
                      : const Color(0x4034D399),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8, // px-2
                  vertical: 4, // py-1
                ),
                child: Row(
                  spacing: 12, // gap-3
                  children: [
                    leading,
                    if (item.kind == BeuiAttachmentKind.audio)
                      ..._audioSlots(context)
                    else
                      ..._fileSlots(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(4), // p-1
      decoration: BoxDecoration(
        color: colors.muted.withValues(alpha: colors.muted.a * 0.7),
        borderRadius: BorderRadius.circular(16), // rounded-2xl
      ),
      child: Row(
        spacing: 4, // gap-1
        children: [
          Expanded(child: inner),
          Center(
            child: _RowAction(
              state: _actionState,
              label: item.name,
              colors: colors,
              t: t,
              reduce: reduce,
              retryable: retryable,
              onRemove: onRemove,
              onRetry: onRetry,
              onCancel: onCancel,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _fileSlots(BuildContext context) {
    final formatNumber = BeuiLocaleProvider.maybeOf(context)?.formatNumber;
    final size = _formatBytes(item.size, formatNumber);
    final trailing = item.kind == BeuiAttachmentKind.link ? t('web') : size;
    return [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: colors.foreground,
              ),
            ),
            if (failed)
              Text(
                item.error ?? t('uploadFailed'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: colors.destructive),
              ),
          ],
        ),
      ),
      if (trailing != null)
        Text(
          trailing,
          style: TextStyle(fontSize: 12, color: colors.mutedForeground),
        ),
      if (onOpenLink != null && item.kind == BeuiAttachmentKind.link)
        _IconButton(
          icon: BeuiAgentTheme.of(context).icons.externalLink,
          semanticsLabel: t('open', {'name': item.name}),
          size: 32, // size-8
          radius: 16, // rounded-full
          iconSize: 16,
          colors: colors,
          reduce: reduce,
          foreground: colors.mutedForeground,
          hoverForeground: colors.foreground,
          hoverBackground: colors.muted,
          onPressed: onOpenLink!,
        ),
    ];
  }

  List<Widget> _audioSlots(BuildContext context) {
    final duration = item.duration;
    final progress = duration != null && duration > Duration.zero
        ? ((item.currentTime ?? Duration.zero).inMilliseconds /
                  duration.inMilliseconds)
              .clamp(0.0, 1.0)
        : 0.0;
    final timeStyle = TextStyle(
      fontSize: 12,
      color: colors.mutedForeground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return [
      SizedBox(
        width: 36, // w-9
        child: Text(_formatDuration(item.currentTime), style: timeStyle),
      ),
      Expanded(
        child: _Waveform(
          progress: progress,
          playing: playing,
          reduce: reduce,
          colors: colors,
          name: item.name,
          duration: duration,
          onSeek: onSeek,
        ),
      ),
      SizedBox(
        width: 36,
        child: Text(
          _formatDuration(item.duration),
          textAlign: TextAlign.right,
          style: timeStyle,
        ),
      ),
      _PlayToggle(
        playing: playing,
        label: item.name,
        colors: colors,
        reduce: reduce,
        onPressed: onAudioToggle,
        t: t,
      ),
    ];
  }
}

/// The emerald upload wash: `scaleX 0 → 1` over `UPLOAD_PROGRESS_MS` with
/// EASE_OUT, fading out (not shrinking) when the row settles.
class _UploadWash extends StatefulWidget {
  const _UploadWash({
    required this.show,
    required this.reduce,
    required this.label,
    required this.color,
    this.progress,
  });

  final bool show;
  final bool reduce;
  final String label;
  final Color color;

  /// Real transfer progress, 0-1. Null keeps the timed simulation.
  final double? progress;

  @override
  State<_UploadWash> createState() => _UploadWashState();
}

class _UploadWashState extends State<_UploadWash> {
  int _epoch = 0;
  late bool _alive = widget.show;

  @override
  void didUpdateWidget(_UploadWash old) {
    super.didUpdateWidget(old);
    if (widget.show && !old.show) {
      setState(() {
        _epoch++;
        _alive = true;
      });
    }
  }

  Widget _fillBar(double t) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: t.clamp(0.0, 1.0),
      heightFactor: 1,
      child: ColoredBox(color: widget.color),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!_alive && !widget.show) return const SizedBox.shrink();
    // With a real progress value the bar tracks the transfer and eases to each
    // new value; without one it replays the source's fixed-duration sweep.
    final fill = widget.progress != null
        ? SingleMotionBuilder(
            value: widget.progress!.clamp(0.0, 1.0),
            motion: const CurvedMotion(
              Duration(milliseconds: 280),
              beuiEaseOut,
            ),
            active: !widget.reduce,
            builder: (context, t, _) => _fillBar(t),
          )
        : SingleMotionBuilder(
            key: ValueKey(_epoch),
            value: 1,
            from: 0,
            motion: CurvedMotion(
              widget.reduce
                  ? const Duration(milliseconds: 100)
                  : _uploadProgress,
              beuiEaseOut,
            ),
            builder: (context, t, _) => _fillBar(t),
          );

    return IgnorePointer(
      child: Semantics(
        label: widget.label,
        child: SingleMotionBuilder(
          value: widget.show ? 1.0 : 0.0,
          from: 1,
          motion: _itemTransition,
          onAnimationStatusChanged: (status) {
            if (!widget.show &&
                status == AnimationStatus.dismissed &&
                mounted) {
              setState(() => _alive = false);
            }
          },
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
          child: fill,
        ),
      ),
    );
  }
}

/// Audio waveform. Bars left of the playhead take the foreground colour; while
/// playing every bar pulses `scaleY [0.72, 1, 0.78]` on a 0.55s EASE_OUT loop
/// staggered by index.
class _Waveform extends StatefulWidget {
  const _Waveform({
    required this.progress,
    required this.playing,
    required this.reduce,
    required this.colors,
    required this.name,
    required this.duration,
    required this.onSeek,
  });

  final double progress;
  final bool playing;
  final bool reduce;
  final BeuiColors colors;

  /// Attachment name, for the scrubber's accessible label.
  final String name;

  /// Total length, needed to turn an x position into a playhead [Duration].
  final Duration? duration;

  /// Non-null makes the waveform a real scrubber. See
  /// [BeuiAttachmentUpload.onSeek].
  final ValueChanged<Duration>? onSeek;

  /// Whether this instance accepts input at all.
  bool get seekable =>
      onSeek != null && duration != null && duration! > Duration.zero;

  @override
  State<_Waveform> createState() => _WaveformState();
}

/// Keyboard scrub step, as a fraction of the total. |delta| > 1 means "jump to
/// the end in that direction".
class _SeekIntent extends Intent {
  const _SeekIntent(this.delta);

  final double delta;
}

class _WaveformState extends State<_Waveform>
    with SingleTickerProviderStateMixin {
  bool _focusVisible = false;

  // An endless decorative loop. `motor` has no repeat primitive, so this follows
  // the precedent already set by the sibling BeuiFileUpload's spinner: raw
  // controller for the loop, `motor` for every discrete transition.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: _waveformCycle,
  );

  bool get _animating => widget.playing && !widget.reduce;

  @override
  void initState() {
    super.initState();
    if (_animating) _pulse.repeat();
  }

  @override
  void didUpdateWidget(_Waveform old) {
    super.didUpdateWidget(old);
    if (_animating && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!_animating && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Source keyframes `[0.72, 1, 0.78]` with EASE_OUT applied per segment.
  static double _scaleAt(double phase) {
    if (phase < 0.5) {
      return 0.72 + (1 - 0.72) * beuiEaseOut.transform(phase * 2);
    }
    return 1 + (0.78 - 1) * beuiEaseOut.transform((phase - 0.5) * 2);
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    // Played bars take bg-primary; the rest stay muted.
    final active = colors.primary;
    final inactive = colors.mutedForeground.withValues(alpha: 0.35);
    final cycleSeconds = _waveformCycle.inMilliseconds / 1000;

    final bars = SizedBox(
      height: 44, // h-11
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          maxWidth: double.infinity,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => Row(
              // Time runs left to right in any language, as [_seekAt] reads it.
              textDirection: TextDirection.ltr,
              mainAxisSize: MainAxisSize.min,
              spacing: 3, // gap-[3px]
              children: [
                for (var i = 0; i < _waveformBars.length; i++)
                  _bar(i, active, inactive, cycleSeconds),
              ],
            ),
          ),
        ),
      ),
    );

    // Read-only: stays decoration, and stays out of the semantics tree so it
    // does not clutter the row with 28 anonymous nodes.
    if (!widget.seekable) return ExcludeSemantics(child: bars);

    // Seekable: a real slider. Tap or drag anywhere along it to scrub, and
    // arrow keys step in 5% increments for anyone not using a pointer.
    return Semantics(
      slider: true,
      label: 'Seek ${widget.name}',
      value: _formatDuration(_positionFor(widget.progress)),
      increasedValue: _formatDuration(
        _positionFor((widget.progress + 0.05).clamp(0.0, 1.0)),
      ),
      decreasedValue: _formatDuration(
        _positionFor((widget.progress - 0.05).clamp(0.0, 1.0)),
      ),
      onIncrease: () => _seekFraction(widget.progress + 0.05),
      onDecrease: () => _seekFraction(widget.progress - 0.05),
      child: BeuiFocusableDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.arrowRight): _SeekIntent(0.05),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _SeekIntent(-0.05),
          SingleActivator(LogicalKeyboardKey.home): _SeekIntent(-2),
          SingleActivator(LogicalKeyboardKey.end): _SeekIntent(2),
        },
        actions: <Type, Action<Intent>>{
          _SeekIntent: CallbackAction<_SeekIntent>(
            onInvoke: (intent) {
              _seekFraction(widget.progress + intent.delta);
              return null;
            },
          ),
        },
        onShowFocusHighlight: (v) => setState(() => _focusVisible = v),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _seekAt(d.localPosition.dx),
          onHorizontalDragStart: (d) => _seekAt(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => _seekAt(d.localPosition.dx),
          child: BeuiFocusRing(
            focused: _focusVisible,
            borderRadius: BorderRadius.circular(6),
            child: ExcludeSemantics(child: bars),
          ),
        ),
      ),
    );
  }

  Duration _positionFor(double fraction) => Duration(
    milliseconds: (widget.duration!.inMilliseconds * fraction.clamp(0.0, 1.0))
        .round(),
  );

  void _seekFraction(double fraction) {
    if (!widget.seekable) return;
    widget.onSeek!(_positionFor(fraction.clamp(0.0, 1.0)));
  }

  void _seekAt(double dx) {
    if (!widget.seekable) return;
    final box = context.findRenderObject() as RenderBox?;
    final width = box?.size.width ?? 0;
    if (width <= 0) return;
    _seekFraction(dx / width);
  }

  Widget _bar(int index, Color active, Color inactive, double cycleSeconds) {
    final lit = index / _waveformBars.length <= widget.progress;
    var scale = 1.0;
    if (_animating) {
      final phase =
          (_pulse.value - index * _waveformBarStagger / cycleSeconds) % 1.0;
      scale = _scaleAt(phase < 0 ? phase + 1 : phase);
    }
    return Transform.scale(
      scaleY: scale,
      child: Container(
        width: 3,
        height: _waveformBars[index],
        decoration: BoxDecoration(
          color: lit ? active : inactive,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// The play/pause mark inside the audio row's toggle.
///
/// The source renders `<Play className="size-4 translate-x-px fill-current" />`
/// and `<Pause className="size-4 fill-current" />` — Lucide glyphs with their
/// interiors *filled*. An [Icon] can only draw the icon font's stroked outline,
/// which reads as a hollow triangle against the white disc, so the two marks are
/// painted here instead (spec §3: a source mark with no icon-font equivalent
/// ports to [CustomPaint], never to a bundled asset).
class _PlayGlyphPainter extends CustomPainter {
  const _PlayGlyphPainter({required this.playing, required this.color});

  final bool playing;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Lucide authors both glyphs in a 24-unit box and strokes them 2 units wide
    // with round joins; filling *and* stroking the same path is what
    // `fill-current` renders.
    final s = size.width / 24;
    // `translate-x-px` nudges the triangle right so it reads centred in the
    // disc; the pause bars are already symmetric and take no offset.
    final dx = playing ? 0.0 : 1.0;
    final path = Path();
    if (playing) {
      for (final x in const [6.0, 14.0]) {
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x * s, 4 * s, 4 * s, 16 * s),
            Radius.circular(s),
          ),
        );
      }
    } else {
      path
        ..moveTo(6 * s + dx, 3 * s)
        ..lineTo(20 * s + dx, 12 * s)
        ..lineTo(6 * s + dx, 21 * s)
        ..close();
    }
    canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(_PlayGlyphPainter old) =>
      old.playing != playing || old.color != color;
}

/// Audio play/pause toggle — glyph swaps with a 0.2s EASE_OUT scale/fade,
/// press dips to 0.94 on SPRING_PRESS.
class _PlayToggle extends StatefulWidget {
  const _PlayToggle({
    required this.playing,
    required this.label,
    required this.colors,
    required this.reduce,
    required this.onPressed,
    required this.t,
  });

  final bool playing;
  final String label;
  final BeuiColors colors;
  final bool reduce;
  final VoidCallback? onPressed;
  final BeuiTranslator t;

  @override
  State<_PlayToggle> createState() => _PlayToggleState();
}

class _PlayToggleState extends State<_PlayToggle> {
  bool _pressed = false;
  bool _focusVisible = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    Widget button = BeuiFocusRing(
      focused: _focusVisible,
      borderRadius: BorderRadius.circular(18), // half of size-9, i.e. a circle
      child: Container(
        width: 36, // size-9
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary, // bg-primary
          shape: BoxShape.circle,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: beuiEaseOut,
          switchOutCurve: beuiEaseOut,
          transitionBuilder: (child, animation) {
            final fade = FadeTransition(opacity: animation, child: child);
            if (widget.reduce) return fade;
            return ScaleTransition(
              scale: Tween<double>(begin: 0.8, end: 1).animate(animation),
              child: fade,
            );
          },
          child: SizedBox(
            key: ValueKey(widget.playing),
            width: 16, // size-4
            height: 16,
            child: CustomPaint(
              painter: _PlayGlyphPainter(
                playing: widget.playing,
                color: colors.primaryForeground, // text-primary-foreground
              ),
            ),
          ),
        ),
      ),
    );

    button = SingleMotionBuilder(
      value: _pressed && !widget.reduce ? 0.94 : 1.0,
      from: 1,
      motion: beuiSpringPress,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: button,
    );

    return Semantics(
      button: true,
      label: widget.t(widget.playing ? 'pause' : 'play', {
        'name': widget.label,
      }),
      enabled: widget.onPressed != null,
      child: BeuiFocusableDetector(
        enabled: widget.onPressed != null,
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _focusVisible = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: button,
        ),
      ),
    );
  }
}

/// The trailing slot — source `RowAction`.
class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.onCancel,
    required this.state,
    required this.label,
    required this.colors,
    required this.t,
    required this.reduce,
    required this.retryable,
    required this.onRemove,
    required this.onRetry,
  });

  final _RowActionState state;
  final String label;
  final BeuiColors colors;
  final BeuiTranslator t;
  final bool reduce;
  final bool retryable;
  final VoidCallback onRemove;
  final VoidCallback onRetry;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final isDark = colors.brightness == Brightness.dark;
    switch (state) {
      case _RowActionState.uploading:
        // The slot used to go blank for the whole transfer, so a mistaken
        // 200MB attachment could not be stopped — you waited for it to finish
        // and then deleted it. With `onCancel` wired it holds a cancel
        // control, deliberately labelled as cancelling rather than removing.
        if (onCancel == null) return const SizedBox(width: 36, height: 36);
        return _IconButton(
          icon: LucideIcons.x,
          semanticsLabel: 'Cancel upload of $label',
          tooltip: 'Cancel upload',
          size: 36,
          radius: 18, // rounded-full
          iconSize: 16,
          colors: colors,
          reduce: reduce,
          foreground: colors.mutedForeground,
          hoverForeground: colors.foreground,
          hoverBackground: colors.muted,
          onPressed: onCancel!,
        );

      case _RowActionState.complete:
        return BeuiTooltip(
          content: Text(t('uploadComplete')),
          delay: const Duration(milliseconds: 100),
          child: Semantics(
            liveRegion: true,
            label: t('uploadCompleteFor', {'name': label}),
            child: SingleMotionBuilder(
              value: 1,
              from: 0,
              motion: _itemTransition,
              builder: (context, t, child) {
                final clamped = t.clamp(0.0, 1.0);
                final faded = Opacity(opacity: clamped, child: child);
                return reduce
                    ? faded
                    : Transform.scale(
                        scale: 0.75 + 0.25 * clamped,
                        child: faded,
                      );
              },
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  LucideIcons.check,
                  size: 16,
                  // text-emerald-600 dark:text-emerald-400
                  color: isDark
                      ? const Color(0xFF34D399)
                      : const Color(0xFF059669),
                ),
              ),
            ),
          ),
        );

      case _RowActionState.removing:
        return BeuiTooltip(
          content: Text(t('removingAttachment')),
          delay: const Duration(milliseconds: 100),
          child: Semantics(
            liveRegion: true,
            label: t('removing', {'name': label}),
            child: SizedBox(
              width: 36,
              height: 36,
              child: reduce
                  ? Icon(
                      LucideIcons.loader_circle,
                      size: 16,
                      color: colors.mutedForeground,
                    )
                  : _RemovingSpinner(color: colors.mutedForeground),
            ),
          ),
        );

      case _RowActionState.failed:
        if (!retryable) {
          return BeuiTooltip(
            content: Text(t('uploadFailed')),
            delay: const Duration(milliseconds: 100),
            child: Semantics(
              liveRegion: true,
              label: t('uploadFailedFor', {'name': label}),
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  LucideIcons.circle_alert,
                  size: 16,
                  color: colors.destructive,
                ),
              ),
            ),
          );
        }
        return _IconButton(
          icon: LucideIcons.rotate_ccw,
          semanticsLabel: t('retry', {'name': label}),
          tooltip: t('retryUpload'),
          size: 36,
          radius: 18, // rounded-full
          iconSize: 16,
          colors: colors,
          reduce: reduce,
          foreground: colors.destructive,
          hoverForeground: colors.destructive,
          hoverBackground: colors.destructive.withValues(alpha: 0.1),
          onPressed: onRetry,
        );

      case _RowActionState.idle:
        return _IconButton(
          icon: LucideIcons.x,
          semanticsLabel: t('remove', {'name': label}),
          tooltip: t('removeAttachment'),
          size: 36,
          radius: 18, // rounded-full
          iconSize: 16,
          colors: colors,
          reduce: reduce,
          foreground: colors.mutedForeground,
          hoverForeground: colors.foreground,
          hoverBackground: colors.muted,
          onPressed: onRemove,
        );
    }
  }
}

/// The pending-removal spinner — 0.7s linear loop (source `repeat: Infinity`).
class _RemovingSpinner extends StatefulWidget {
  const _RemovingSpinner({required this.color});

  final Color color;

  @override
  State<_RemovingSpinner> createState() => _RemovingSpinnerState();
}

class _RemovingSpinnerState extends State<_RemovingSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: RotationTransition(
      turns: _controller,
      child: Icon(LucideIcons.loader_circle, size: 16, color: widget.color),
    ),
  );
}

/// A focusable, tooltipped icon button with the source's `whileTap: 0.92`
/// SPRING_PRESS squish and hover colour swap.
class _IconButton extends StatefulWidget {
  const _IconButton({
    required this.icon,
    required this.semanticsLabel,
    this.tooltip,
    this.autofocus = false,
    required this.size,
    required this.radius,
    required this.iconSize,
    required this.colors,
    required this.reduce,
    required this.foreground,
    required this.hoverForeground,
    required this.hoverBackground,
    required this.onPressed,
    this.background = Colors.transparent,
    this.borderColor,
  });

  final IconData icon;
  final String semanticsLabel;

  /// The hover hint, or null for no tooltip (the source has none on this
  /// control).
  final String? tooltip;

  /// Takes initial focus when its subtree opens: the preview's close button
  /// does, so the overlay's trap has something to land on.
  final bool autofocus;
  final double size;
  final double radius;
  final double iconSize;
  final BeuiColors colors;
  final bool reduce;
  final Color foreground;
  final Color hoverForeground;
  final Color hoverBackground;
  final VoidCallback onPressed;
  final Color background;
  final Color? borderColor;

  @override
  State<_IconButton> createState() => _IconButtonState();
}

class _IconButtonState extends State<_IconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focusVisible = false;

  @override
  Widget build(BuildContext context) {
    Widget button = BeuiFocusRing(
      focused: _focusVisible,
      borderRadius: BorderRadius.circular(widget.radius),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150), // transition-colors
        curve: beuiEaseOut,
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _hovered ? widget.hoverBackground : widget.background,
          borderRadius: BorderRadius.circular(widget.radius),
          border: widget.borderColor == null
              ? null
              : Border.all(color: widget.borderColor!),
        ),
        child: Icon(
          widget.icon,
          size: widget.iconSize,
          color: _hovered ? widget.hoverForeground : widget.foreground,
        ),
      ),
    );

    button = SingleMotionBuilder(
      value: _pressed && !widget.reduce ? 0.92 : 1.0,
      from: 1,
      motion: beuiSpringPress,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: button,
    );

    final control = Semantics(
      button: true,
      label: widget.semanticsLabel,
      child: BeuiFocusableDetector(
        autofocus: widget.autofocus,
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _focusVisible = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: button,
        ),
      ),
    );
    final tooltip = widget.tooltip;
    if (tooltip == null) return control;
    return MergeSemantics(
      child: BeuiTooltip(
        content: Text(tooltip),
        delay: const Duration(milliseconds: 100),
        child: control,
      ),
    );
  }
}

/// The image row's thumbnail — hover shows a larger preview, tap opens the
/// full-screen overlay.
class _ImageThumbnail extends StatefulWidget {
  const _ImageThumbnail({
    required this.item,
    required this.colors,
    required this.reduce,
    required this.onPreview,
    required this.t,
    super.key,
  });

  final BeuiAttachmentUploadItem item;
  final BeuiColors colors;
  final bool reduce;
  final VoidCallback? onPreview;
  final BeuiTranslator t;

  @override
  State<_ImageThumbnail> createState() => _ImageThumbnailState();
}

/// Hover delay before the preview card opens (source `delay={160}`).
const _previewCardDelay = Duration(milliseconds: 160);

class _ImageThumbnailState extends State<_ImageThumbnail> {
  final LayerLink _link = LayerLink();
  final OverlayPortalController _card = OverlayPortalController();
  Timer? _hoverTimer;
  bool _pressed = false;
  bool _focusVisible = false;

  @override
  void dispose() {
    _hoverTimer?.cancel();
    super.dispose();
  }

  /// Hover opens after [_previewCardDelay]; keyboard focus opens at once, as
  /// the source's tooltip does on focus.
  void _setHovered(bool hovered) {
    _hoverTimer?.cancel();
    if (hovered) {
      _hoverTimer = Timer(_previewCardDelay, () {
        if (mounted) _card.show();
      });
    } else {
      _card.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final preview = widget.item.preview;
    if (preview == null || widget.onPreview == null) {
      return SizedBox(
        width: 32, // size-8
        height: 32,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.muted,
            borderRadius: BorderRadius.circular(8), // rounded-lg
          ),
          child: Icon(
            LucideIcons.file_image,
            size: 16,
            color: colors.mutedForeground,
          ),
        ),
      );
    }

    Widget thumb = BeuiFocusRing(
      focused: _focusVisible,
      borderRadius: BorderRadius.circular(10), // rounded-[10px]
      child: Container(
        width: 36, // size-9
        height: 36,
        decoration: BoxDecoration(
          color: colors.muted,
          borderRadius: BorderRadius.circular(10), // rounded-[10px]
          border: Border.all(
            color: colors.border.withValues(alpha: colors.border.a * 0.7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image(image: preview, fit: BoxFit.cover),
      ),
    );

    thumb = SingleMotionBuilder(
      value: _pressed && !widget.reduce ? 0.94 : 1.0,
      from: 1,
      motion: beuiSpringPress,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: thumb,
    );

    // The source's tooltip card (`rounded-2xl p-1 shadow-xl`, a 128px image and
    // the caption). BeuiTooltip's fixed bubble cannot take that surface, so the
    // card is anchored here with an OverlayPortal and never takes layout space.
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(16), // rounded-2xl
        boxShadow: _attachmentShadowXl,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4), // p-1
        child: SizedBox(
          width: 128, // w-32
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12), // rounded-xl
                child: SizedBox(
                  height: 80, // h-20
                  width: 128,
                  child: Image(image: preview, fit: BoxFit.cover),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(
                  top: 4,
                  bottom: 2,
                  left: 4,
                  right: 4,
                ),
                child: Text(
                  widget.t('clickToPreview'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11, // text-[11px]
                    fontWeight: FontWeight.w500,
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    thumb = MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: thumb,
    );

    return OverlayPortal(
      controller: _card,
      overlayChildBuilder: (context) => CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topCenter,
        followerAnchor: Alignment.bottomCenter,
        offset: const Offset(0, -8), // sideOffset 8
        child: IgnorePointer(child: ExcludeSemantics(child: card)),
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: Semantics(
          button: true,
          image: true,
          label: widget.t('preview', {'name': widget.item.name}),
          child: BeuiFocusableDetector(
            mouseCursor: SystemMouseCursors.click,
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onPreview?.call();
                  return null;
                },
              ),
            },
            onShowFocusHighlight: (value) {
              setState(() => _focusVisible = value);
              if (value) {
                _card.show();
              } else {
                _card.hide();
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => setState(() => _pressed = true),
              onTapUp: (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              onTap: () {
                _card.hide();
                widget.onPreview?.call();
              },
              child: thumb,
            ),
          ),
        ),
      ),
    );
  }
}

/// The full-screen image preview.
///
/// The source glides the `<img>` between the row and the dialog with a Framer
/// `layoutId`. Per spec §6 that ports to a measured-`Rect` glide on
/// [beuiSpringLayout]: the dialog image measures its own laid-out rect one frame
/// after layout (the sanctioned one-frame-late caveat) and springs *from* the
/// thumbnail's global rect toward it, transform-only. Under reduced motion the
/// morph is dropped entirely and only the fade remains — exactly the source's
/// `layoutId={reduce ? undefined : …}` branch.
class _ImagePreviewLayer extends StatefulWidget {
  const _ImagePreviewLayer({
    required this.item,
    required this.origin,
    required this.colors,
    required this.reduce,
    required this.animation,
    required this.open,
    required this.onClose,
    required this.t,
  });

  final BeuiAttachmentUploadItem item;
  final Rect? origin;
  final BeuiColors colors;
  final bool reduce;
  final Animation<double> animation;

  /// The declarative `open` the overlay reads; the close button springs with it.
  final bool open;
  final VoidCallback onClose;
  final BeuiTranslator t;

  @override
  State<_ImagePreviewLayer> createState() => _ImagePreviewLayerState();
}

class _ImagePreviewLayerState extends State<_ImagePreviewLayer> {
  final GlobalKey _imageKey = GlobalKey();
  Rect? _target;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    final box = _imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !mounted) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect != _target) setState(() => _target = rect);
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final media = MediaQuery.sizeOf(context);
    final preview = widget.item.preview;

    Widget image = ConstrainedBox(
      key: _imageKey,
      constraints: BoxConstraints(
        maxWidth: media.width * 0.9,
        maxHeight: media.height * 0.9,
      ),
      // shadow-2xl sits on the image's own rounded box.
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16), // rounded-2xl
          boxShadow: _attachmentShadow2xl,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16), // rounded-2xl
          child: preview == null
              ? const SizedBox.shrink()
              : Image(image: preview, fit: BoxFit.contain),
        ),
      ),
    );

    // Shared-layout glide: place the image at the thumbnail's rect at t = 0 and
    // spring to its own measured rect. Transform-only, per the motion rules.
    final origin = widget.origin;
    final target = _target;
    if (!widget.reduce &&
        origin != null &&
        target != null &&
        target.width > 0) {
      final delta = origin.center - target.center;
      final scale = origin.width / target.width;
      image = SingleMotionBuilder(
        value: 1,
        from: 0,
        motion: beuiSpringLayout,
        builder: (context, t, child) => Transform.translate(
          offset: Offset.lerp(delta, Offset.zero, t.clamp(0.0, 1.0))!,
          child: Transform.scale(
            scale: scale + (1 - scale) * t.clamp(0.0, 1.0),
            child: child,
          ),
        ),
        child: image,
      );
    }

    // `fixed inset-4 sm:inset-8`: 16px, and 32px from 640px wide.
    final inset = media.width >= 640 ? 32.0 : 16.0;
    final closeLabel = widget.t('closePreview');

    return FadeTransition(
      opacity: widget.animation.drive(CurveTween(curve: beuiEaseOut)),
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: widget.t('previewOf', {'name': widget.item.name}),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The source hangs the close button off the image's corner
                // (`-right-3 -top-3`). Reserving that overhang inside the stack
                // instead of positioning negatively keeps the same geometry AND
                // keeps the button hit-testable — Flutter drops pointer events
                // for children painted outside their parent's bounds, where CSS
                // would still deliver the click. The sentinel floors the stack
                // at the button's own footprint so a very small (or not yet
                // decoded) image can't shrink the close target out of reach.
                const SizedBox(width: 48, height: 48),
                Padding(
                  padding: const EdgeInsets.only(right: 12, top: 12),
                  child: image,
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  // The source's close button springs in from scale 0.8 with
                  // SPRING_PRESS, on the same `open` that drives the panel.
                  child: SingleMotionBuilder(
                    value: widget.open ? 1.0 : 0.0,
                    from: 0,
                    motion: beuiSpringPress,
                    builder: (context, t, child) {
                      final clamped = t.clamp(0.0, 1.0);
                      final faded = Opacity(opacity: clamped, child: child);
                      return widget.reduce
                          ? faded
                          : Transform.scale(scale: 0.8 + 0.2 * t, child: faded);
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: _attachmentShadowXl,
                      ),
                      child: _IconButton(
                        icon: LucideIcons.x,
                        semanticsLabel: closeLabel,
                        autofocus: true,
                        size: 36,
                        radius: 18, // rounded-full
                        iconSize: 16,
                        colors: colors,
                        reduce: widget.reduce,
                        foreground: colors.foreground,
                        hoverForeground: colors.foreground,
                        hoverBackground: colors.muted,
                        background: colors.background,
                        borderColor: colors.border.withValues(
                          alpha: colors.border.a * 0.7,
                        ),
                        onPressed: widget.onClose,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
