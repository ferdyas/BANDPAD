import 'package:flutter/material.dart';

import '../models/chord.dart';

/// Touch pad button using raw [Listener] so each multi-touch pointer ID is
/// tracked independently without GestureDetector conflicts or stuck notes.
class ChordPad extends StatelessWidget {
  const ChordPad({
    super.key,
    required this.chord,
    this.displayLabel,
    required this.isActive,
    required this.onPointerDownId,
    required this.onPointerReleaseId,
  });

  final ChordPadData chord;
  final String? displayLabel;
  final bool isActive;
  final void Function(int pointerId, String chordId) onPointerDownId;
  final void Function(int pointerId, String chordId, String reason)
      onPointerReleaseId;

  @override
  Widget build(BuildContext context) {
    final String activeId = displayLabel ?? chord.id;
    final bool isMinor = chord.isMinor;

    // Black–Gold palette: warmer dark surface for Major, deeper for Minor.
    final List<Color> idleGradient = isMinor
        ? const [Color(0xFF1A1A1A), Color(0xFF111111)]
        : const [Color(0xFF242118), Color(0xFF16140F)];
    final List<Color> activeGradient = isMinor
        ? const [Color(0xFFFFCA28), Color(0xFFEF6C00)]
        : const [Color(0xFFFFD54F), Color(0xFFFFA000)];
    final Color borderColor = isActive
        ? const Color(0xFFFFF8E1)
        : (isMinor
            ? const Color(0xFF333333)
            : const Color(0xFF4F4222));
    final Color labelColor = isActive ? const Color(0xFF0D0D0D) : Colors.white;
    final Color hintColor = isActive
        ? const Color(0xFF0D0D0D).withValues(alpha: 0.72)
        : const Color(0xFFBDBDBD);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) => onPointerDownId(event.pointer, activeId),
      onPointerUp: (event) =>
          onPointerReleaseId(event.pointer, activeId, 'pointerUp'),
      onPointerCancel: (event) =>
          onPointerReleaseId(event.pointer, activeId, 'pointerCancel'),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 65),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isActive ? activeGradient : idleGradient,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: isActive ? 2.2 : 1.1),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: const Color(0xFFFFD54F).withValues(alpha: 0.45),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ]
              : const [],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: isActive ? 0.16 : 0.45),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: isActive
                        ? Colors.black12
                        : const Color(0xFFFFD54F).withValues(alpha: 0.16),
                  ),
                ),
                child: Text(
                  chord.keyLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: hintColor,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        activeId,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: labelColor,
                        ),
                      ),
                      Text(
                        isMinor ? 'Minor' : 'Mayor',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: hintColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
