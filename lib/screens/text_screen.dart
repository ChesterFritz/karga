import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../ui/directions.dart';
import '../ui/parts.dart';
import '../ui/tint.dart';

/// One of the texts in assets/text. GitHub shows the same files, so there is
/// only one version of each. They use a small part of Markdown: a title,
/// headings, paragraphs, bullets and links.
class TextScreen extends StatefulWidget {
  const TextScreen(this.name, {super.key, this.sampleNote = false, this.foot});
  final String name;

  /// Say on top how the test version differs.
  final bool sampleNote;
  final Widget? foot;

  @override
  State<TextScreen> createState() => _TextScreenState();
}

class _TextScreenState extends State<TextScreen> {
  late final Future<List<Block>> _text = rootBundle.loadString('assets/text/${widget.name}.md').then(blocksOf);

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(alignment: Alignment.centerLeft, child: TextLink('Back', onTap: () => Navigator.pop(context))),
            ),
            Expanded(
              child: FutureBuilder(
                future: _text,
                builder: (context, text) => ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    for (final (i, b) in (text.data ?? const <Block>[]).indexed) ...[
                      _block(b, ink),
                      if (i == 0 && widget.sampleNote && AppScope.of(context).source.isSample)
                        Container(
                          margin: const EdgeInsets.only(top: 16),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: ink.mist, borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            'You have the test version. Its prices are made up, and nothing you log leaves your phone.',
                            style: type(Txt.body, weight: Txt.strong, color: ink.text, height: 1.4),
                          ),
                        ),
                    ],
                    if (text.hasData) ?widget.foot,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _block(Block b, Tint ink) => switch (b.kind) {
    Kind.title => Semantics(
      header: true,
      child: Text(b.text, style: type(Txt.title, weight: Txt.strong, color: ink.text, height: 1.08)),
    ),
    Kind.heading => Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Semantics(
        header: true,
        child: Text(b.text, style: type(Txt.lead, weight: Txt.strong, color: ink.text, height: 1.2)),
      ),
    ),
    Kind.words => Padding(padding: const EdgeInsets.only(top: 12), child: _Words(b.text)),
    Kind.bullet => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: SizedBox(width: 20, child: Text('•', style: type(Txt.body, weight: Txt.strong, color: ink.soft, height: 1.45))),
          ),
          Expanded(child: _Words(b.text)),
        ],
      ),
    ),
  };
}

/// Running text whose links can be tapped.
class _Words extends StatefulWidget {
  const _Words(this.text);
  final String text;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  final _taps = <TapGestureRecognizer>[];
  late final _parts = partsOf(widget.text);

  @override
  void initState() {
    super.initState();
    for (final p in _parts) {
      if (p.address case final to?) _taps.add(TapGestureRecognizer()..onTap = () => openPage(context, to));
    }
  }

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context);
    var link = 0;
    return Text.rich(
      TextSpan(
        style: type(Txt.body, color: ink.text, height: 1.45),
        children: [
          for (final p in _parts)
            p.address == null
                ? TextSpan(text: p.text)
                : TextSpan(
                    text: p.text,
                    recognizer: _taps[link++],
                    style: type(Txt.body, weight: Txt.strong, color: ink.text, height: 1.45, decoration: TextDecoration.underline),
                  ),
        ],
      ),
    );
  }
}

enum Kind { title, heading, words, bullet }

typedef Block = ({Kind kind, String text});

/// Splits a text into its blocks. Lines that follow each other belong together.
List<Block> blocksOf(String text) {
  final out = <Block>[];
  var open = false;
  for (final line in text.split('\n').map((l) => l.trim())) {
    final (kind, rest) = line.startsWith('# ')
        ? (Kind.title, line.substring(2))
        : line.startsWith('## ')
        ? (Kind.heading, line.substring(3))
        : line.startsWith('- ')
        ? (Kind.bullet, line.substring(2))
        : (null, line);
    if (rest.isEmpty) {
      open = false;
    } else if (kind == null && open) {
      out.last = (kind: out.last.kind, text: '${out.last.text} $rest');
    } else {
      out.add((kind: kind ?? Kind.words, text: rest));
      open = kind == null || kind == Kind.bullet;
    }
  }
  return out;
}

/// Splits running text at its `[links](https://...)`.
List<({String text, String? address})> partsOf(String text) {
  final out = <({String text, String? address})>[];
  var at = 0;
  for (final m in RegExp(r'\[([^\]]+)\]\((https://[^)\s]+)\)').allMatches(text)) {
    if (m.start > at) out.add((text: text.substring(at, m.start), address: null));
    out.add((text: m[1]!, address: m[2]));
    at = m.end;
  }
  if (at < text.length) out.add((text: text.substring(at), address: null));
  return out;
}
