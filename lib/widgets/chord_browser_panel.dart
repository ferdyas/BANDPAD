import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../services/chord_parser.dart';

/// Right-hand split panel combining an embedded WebView (ChordTela / Ultimate
/// Guitar) with Clean Reader Mode, Auto-Play, and Step-Next controls.
class ChordBrowserPanel extends StatefulWidget {
  const ChordBrowserPanel({
    super.key,
    required this.parsedSong,
    required this.activeChordIndex,
    required this.autoPlayEnabled,
    required this.beatsPerChord,
    required this.onSongScanned,
    required this.onClearSong,
    required this.onSelectChordIndex,
    required this.onToggleAutoPlay,
    required this.onChangeBeatsPerChord,
    required this.onPrevChord,
    required this.onNextChord,
    required this.onClose,
    this.webViewBuilder,
  });

  final ParsedSong? parsedSong;
  final int activeChordIndex;
  final bool autoPlayEnabled;
  final int beatsPerChord;
  final void Function(ParsedSong song) onSongScanned;
  final VoidCallback onClearSong;
  final void Function(int index) onSelectChordIndex;
  final VoidCallback onToggleAutoPlay;
  final void Function(int beats) onChangeBeatsPerChord;
  final VoidCallback onPrevChord;
  final VoidCallback onNextChord;
  final VoidCallback onClose;

  /// Optional override for widget tests that cannot host native WebView FFI.
  final Widget Function(BuildContext context)? webViewBuilder;

  @override
  State<ChordBrowserPanel> createState() => _ChordBrowserPanelState();
}

class _ChordBrowserPanelState extends State<ChordBrowserPanel> {
  static const String _defaultUrl = 'https://www.chordtela.com';

  final TextEditingController _urlController =
      TextEditingController(text: _defaultUrl);
  final TextEditingController _webPasteController = TextEditingController();
  final ScrollController _readerScrollController = ScrollController();

  InAppWebViewController? _webController;
  double _loadProgress = 0.0;
  bool _isScanning = false;
  String? _statusMessage;

  @override
  void didUpdateWidget(covariant ChordBrowserPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeChordIndex != oldWidget.activeChordIndex &&
        widget.parsedSong != null &&
        _readerScrollController.hasClients) {
      final chords = widget.parsedSong!.chords;
      if (widget.activeChordIndex >= 0 &&
          widget.activeChordIndex < chords.length) {
        final int lineIdx = chords[widget.activeChordIndex].lineIndex;
        final double totalLines =
            widget.parsedSong!.lines.length.clamp(1, 10000).toDouble();
        final double target =
            (lineIdx / totalLines) * _readerScrollController.position.maxScrollExtent;
        _readerScrollController.animateTo(
          target.clamp(0.0, _readerScrollController.position.maxScrollExtent),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _webPasteController.dispose();
    _readerScrollController.dispose();
    super.dispose();
  }

  void _parseAndLoadPastedText(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() => _statusMessage = 'Tempel teks lirik & chord terlebih dahulu.');
      return;
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      setState(() {
        _statusMessage =
            'Itu URL, bukan teks lagu. Copy isi lirik + chord dari halaman web, lalu paste di sini.';
      });
      return;
    }
    final song = ChordParser.parseRawText(trimmed, title: 'Pasted Chord Sheet');
    if (song.chords.isEmpty) {
      setState(() => _statusMessage = 'Chord tidak ditemukan di teks.');
    } else {
      setState(() => _statusMessage = null);
      widget.onSongScanned(song);
    }
  }

  void _navigateTo(String rawUrl) {
    String url = rawUrl.trim();
    if (url.isEmpty) {
      return;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    _urlController.text = url;
    _webController?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  Future<void> _openPasteDialog() async {
    final TextEditingController pasteCtrl = TextEditingController();
    final String? raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181818),
        title: const Text(
          'Paste Lirik & Chord',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: TextField(
              key: const Key('paste_chord_input'),
              controller: pasteCtrl,
              maxLines: 6,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: const InputDecoration(
                hintText: 'Tempel teks chord dari ChordTela / UG di sini...',
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('paste_chord_submit'),
            onPressed: () => Navigator.of(ctx).pop(pasteCtrl.text),
            child: const Text('Parse Chord'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 350), pasteCtrl.dispose);
    if (raw == null || !mounted) {
      return;
    }
    _parseAndLoadPastedText(raw);
  }

  Future<void> _scanCurrentPage() async {
    if (_webController == null) {
      setState(() {
        _statusMessage = 'WebView belum siap.';
      });
      return;
    }
    setState(() {
      _isScanning = true;
      _statusMessage = null;
    });
    try {
      final dynamic result = await _webController!.evaluateJavascript(
        source: ChordParser.extractScriptJs,
      );
      final Map<String, dynamic> decoded = result is String
          ? (jsonDecode(result) as Map<String, dynamic>)
          : Map<String, dynamic>.from(result as Map);
      final String title = (decoded['title'] ?? 'Chord Sheet').toString();
      final String text = (decoded['text'] ?? '').toString();
      final ParsedSong song = ChordParser.parseRawText(text, title: title);
      if (song.chords.isEmpty) {
        setState(() {
          _statusMessage = 'Chord tidak ditemukan di halaman ini.';
        });
      } else {
        widget.onSongScanned(song);
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Gagal membaca halaman: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool inReaderMode = widget.parsedSong != null;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFFD54F).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(inReaderMode),
          Expanded(
            child: inReaderMode
                ? _buildReaderBody(widget.parsedSong!)
                : _buildBrowserBody(),
          ),
          if (inReaderMode) _buildReaderControls(widget.parsedSong!),
        ],
      ),
    );
  }

  Widget _buildHeader(bool inReaderMode) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF1A1A1A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Row(
        children: [
          Icon(
            inReaderMode ? Icons.menu_book_rounded : Icons.public_rounded,
            size: 16,
            color: const Color(0xFFFFD54F),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              inReaderMode
                  ? widget.parsedSong!.title
                  : 'Chord Browser (Zero-AI)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          if (inReaderMode)
            TextButton.icon(
              key: const Key('back_to_browser_button'),
              onPressed: widget.onClearSong,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: const Color(0xFFFFD54F),
              ),
              icon: const Icon(Icons.language_rounded, size: 14),
              label: const Text('Browser', style: TextStyle(fontSize: 11)),
            ),
          IconButton(
            key: const Key('close_browser_button'),
            visualDensity: VisualDensity.compact,
            tooltip: 'Tutup Panel',
            onPressed: widget.onClose,
            icon: const Icon(Icons.close_rounded, size: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildBrowserBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    key: const Key('browser_url_field'),
                    controller: _urlController,
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF0B0B0B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Colors.white12),
                      ),
                    ),
                    onSubmitted: _navigateTo,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              FilledButton(
                key: const Key('browser_go_button'),
                onPressed: () => _navigateTo(_urlController.text),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFF262626),
                  foregroundColor: const Color(0xFFFFD54F),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('Go', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              ActionChip(
                label: const Text('ChordTela', style: TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                onPressed: () => _navigateTo('https://www.chordtela.com'),
              ),
              ActionChip(
                label: const Text(
                  'Ultimate Guitar',
                  style: TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    _navigateTo('https://tabs.ultimate-guitar.com'),
              ),
              FilledButton.icon(
                key: const Key('scan_chord_button'),
                onPressed: _isScanning ? null : _scanCurrentPage,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFFFFD54F),
                  foregroundColor: const Color(0xFF0D0D0D),
                ),
                icon: const Icon(Icons.document_scanner_rounded, size: 14),
                label: Text(
                  _isScanning ? 'Scanning...' : 'Scan Chord',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('paste_chord_button'),
                onPressed: _openPasteDialog,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: const Color(0xFFFFD54F),
                  side: const BorderSide(color: Colors.white24),
                ),
                icon: const Icon(Icons.content_paste_rounded, size: 13),
                label: const Text('Paste', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
        if (_loadProgress > 0 && _loadProgress < 1.0)
          LinearProgressIndicator(
            value: _loadProgress,
            minHeight: 2,
            color: const Color(0xFFFFD54F),
            backgroundColor: Colors.white10,
          ),
        if (_statusMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              _statusMessage!,
              style: const TextStyle(fontSize: 11, color: Color(0xFFFFCA28)),
            ),
          ),
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(12),
            ),
            child: widget.webViewBuilder != null
                ? widget.webViewBuilder!(context)
                : (kIsWeb
                    ? _buildWebFallbackBody()
                    : InAppWebView(
                        initialUrlRequest: URLRequest(url: WebUri(_defaultUrl)),
                        initialSettings: InAppWebViewSettings(
                          javaScriptEnabled: true,
                          domStorageEnabled: true,
                          userAgent:
                              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
                        ),
                        onWebViewCreated: (controller) {
                          _webController = controller;
                        },
                        onLoadStop: (_, url) {
                          if (url != null && mounted) {
                            _urlController.text = url.toString();
                          }
                        },
                        onReceivedError: (_, request, error) {
                          if ((request.isForMainFrame ?? true) && mounted) {
                            setState(() {
                              _statusMessage =
                                  'Gagal memuat (${error.description}). Gunakan tombol Paste untuk langsung masuk Clean Reader Mode.';
                            });
                          }
                        },
                        onProgressChanged: (_, progress) {
                          if (mounted) {
                            setState(() => _loadProgress = progress / 100.0);
                          }
                        },
                      )),
          ),
        ),
      ],
    );
  }

  Widget _buildWebFallbackBody() {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF1D1A12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFFFFD54F).withValues(alpha: 0.35),
              ),
            ),
            child: const Text(
              'Mode Web (Chrome/Edge) memblokir embed ChordTela & Ultimate Guitar (X-Frame-Options). '
              'Jalankan di Windows/Android untuk browser langsung, atau copy-paste lirik & chord di bawah ini:',
              style: TextStyle(fontSize: 11, color: Color(0xFFFFE082)),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TextField(
              key: const Key('web_paste_input'),
              controller: _webPasteController,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Tempel lirik & chord di sini (mis. dari ChordTela / UG)...',
                filled: true,
                fillColor: const Color(0xFF0A0A0A),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('web_paste_submit'),
            onPressed: () =>
                _parseAndLoadPastedText(_webPasteController.text),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFFD54F),
              foregroundColor: const Color(0xFF0D0D0D),
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text(
              'Parse & Masuk Clean Reader Mode',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReaderBody(ParsedSong song) {
    return ListView.builder(
      controller: _readerScrollController,
      padding: const EdgeInsets.all(12),
      itemCount: song.lines.length,
      itemBuilder: (context, idx) {
        final line = song.lines[idx];
        if (line.text.isEmpty && line.chords.isEmpty) {
          return const SizedBox(height: 10);
        }
        if (line.chords.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              line.text,
              style: const TextStyle(
                fontSize: 13,
                color: Colors.white,
                height: 1.35,
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final token in line.chords)
                    InkWell(
                      onTap: () => widget.onSelectChordIndex(token.index),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: token.index == widget.activeChordIndex
                              ? const Color(0xFFFFD54F)
                              : const Color(0xFF232018),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: token.index == widget.activeChordIndex
                                ? const Color(0xFFFFF8E1)
                                : const Color(0xFFFFD54F)
                                    .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          token.displayText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: token.index == widget.activeChordIndex
                                ? const Color(0xFF0D0D0D)
                                : const Color(0xFFFFD54F),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (line.text.isNotEmpty &&
                  !line.chords.every((c) => line.text.contains(c.displayText)))
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    line.text,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReaderControls(ParsedSong song) {
    final int total = song.chords.length;
    final String activeLabel =
        widget.activeChordIndex >= 0 && widget.activeChordIndex < total
            ? song.chords[widget.activeChordIndex].playableChordId
            : '—';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF1A1A1A),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: [
          Text(
            '${widget.activeChordIndex + 1}/$total ($activeLabel)',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFFFFD54F),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: widget.beatsPerChord,
                  isDense: true,
                  dropdownColor: const Color(0xFF222222),
                  items: const [
                    DropdownMenuItem(value: 2, child: Text('2 beat', style: TextStyle(fontSize: 11))),
                    DropdownMenuItem(value: 4, child: Text('4 beat', style: TextStyle(fontSize: 11))),
                    DropdownMenuItem(value: 8, child: Text('8 beat', style: TextStyle(fontSize: 11))),
                  ],
                  onChanged: (v) {
                    if (v != null) widget.onChangeBeatsPerChord(v);
                  },
                ),
              ),
              const SizedBox(width: 6),
              FilledButton.tonal(
                key: const Key('autoplay_button'),
                onPressed: widget.onToggleAutoPlay,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: widget.autoPlayEnabled
                      ? const Color(0xFFFFD54F)
                      : const Color(0xFF262626),
                  foregroundColor: widget.autoPlayEnabled
                      ? const Color(0xFF0D0D0D)
                      : Colors.white,
                ),
                child: Text(
                  widget.autoPlayEnabled ? 'Pause' : 'Auto',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                key: const Key('prev_chord_button'),
                visualDensity: VisualDensity.compact,
                tooltip: 'Prev Chord (←)',
                onPressed: widget.onPrevChord,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
              ),
              IconButton(
                key: const Key('next_chord_button'),
                visualDensity: VisualDensity.compact,
                tooltip: 'Next Chord (→)',
                onPressed: widget.onNextChord,
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
