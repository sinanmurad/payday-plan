import 'dart:convert';

import 'command.dart';
import 'day.dart';

/// Ekonomistle konuşmalar. Yalnızca telefonda durur.
class ChatTurn {
  const ChatTurn({
    required this.question,
    required this.raw,
    required this.text,
    this.refs = const {},
    this.commands = const [],
    this.done = false,
    this.math = const [],
  });

  /// Uygulamanın hesabı: ad, alt satır, tutar. Yazıldığı günkü haliyle kalır.
  final List<(String, String, String)> math;

  /// Onay bekleyen değişiklikler; sohbet kapanıp açılınca da durur.
  final List<Command> commands;

  /// Uygulamanın kendi yazdığı sonuç: kaydedildi, vazgeçildi, geri alındı.
  final bool done;

  ChatTurn waiting(List<Command> left) => ChatTurn(
        question: question,
        raw: raw,
        text: text,
        refs: refs,
        commands: left,
        done: done,
        math: math,
      );

  final String question;

  /// Kodlu cevap; yapay zekaya bağlam olarak bu gider, adlar gitmez.
  final String raw;

  /// Ekranda görünen, adlı cevap.
  final String text;

  /// Cevap yazıldığında hangi kod hangi kayıttı. Kodlar sırayla verildiği için
  /// yeni bir kayıt girince değişir; eski cevap [recoded] ile çevrilir.
  final Map<String, String> refs;

  static final _code = RegExp(r'\[([BCDGILS]\d{1,2})\]');

  /// Eski kodların bugünkü karşılığı. [codes]: kayıt kimliği → bugünkü kod.
  String recoded(Map<String, String> codes) => raw.replaceAllMapped(_code, (m) {
        final now = codes[refs[m[1]]];
        return now == null ? '(—)' : '[$now]';
      });

  Map<String, Object?> toJson() => {
        'q': question,
        'raw': raw,
        'text': text,
        'refs': refs,
        if (commands.isNotEmpty)
          'commands': [for (final c in commands) c.toJson()],
        if (done) 'done': true,
        if (math.isNotEmpty)
          'math': [
            for (final (a, b, c) in math) [a, b, c],
          ],
      };

  static ChatTurn? parse(Object? j) {
    if (j is! Map ||
        j['q'] is! String ||
        j['raw'] is! String ||
        j['text'] is! String) {
      return null;
    }
    final refs = j['refs'];
    return ChatTurn(
      question: j['q'] as String,
      raw: j['raw'] as String,
      text: j['text'] as String,
      refs: {
        if (refs is Map)
          for (final e in refs.entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
      commands: [
        if (j['commands'] case final List<Object?> all)
          for (final c in all) ?Command.parse(c),
      ],
      done: j['done'] == true,
      math: [
        if (j['math'] case final List<Object?> all)
          for (final x in all)
            if (x case [final String a, final String b, final String c])
              (a, b, c),
      ],
    );
  }
}

class Chat {
  const Chat({
    required this.id,
    required this.title,
    required this.day,
    this.turns = const [],
    this.linked = const [],
  });

  final String id;
  final String title;

  /// Son mesajın günü.
  final Day day;
  final List<ChatTurn> turns;

  /// Bu sohbete bağlanan öteki sohbetlerin kimlikleri.
  final List<String> linked;

  static const maxTurns = 60;
  static const maxLinks = 3;

  /// Başlık verilmediyse ilk soru.
  static String titleOf(String question) {
    final r = question.replaceAll(RegExp(r'\s+'), ' ').trim().runes.toList();
    return r.length <= 60
        ? String.fromCharCodes(r)
        : '${String.fromCharCodes(r.take(59))}…';
  }

  Chat copyWith({
    String? title,
    Day? day,
    List<ChatTurn>? turns,
    List<String>? linked,
  }) =>
      Chat(
        id: id,
        title: title ?? this.title,
        day: day ?? this.day,
        turns: turns ?? this.turns,
        linked: linked ?? this.linked,
      );

  Chat adding(ChatTurn t, Day today) {
    final all = [...turns, t];
    return copyWith(
      day: today,
      turns: all.length > maxTurns ? all.sublist(all.length - maxTurns) : all,
    );
  }

  /// Bir mesajın yeni hali; sıra ve gün değişmez.
  Chat replacing(ChatTurn old, ChatTurn now) => copyWith(
      turns: [for (final t in turns) identical(t, old) ? now : t]);

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'day': '$day',
        'turns': [for (final t in turns) t.toJson()],
        'linked': linked,
      };

  static Chat? parse(Object? j) {
    if (j is! Map || j['id'] is! String || j['title'] is! String) return null;
    final day = Day.tryParse(j['day']);
    if (day == null) return null;
    final turns = j['turns'];
    final linked = j['linked'];
    return Chat(
      id: j['id'] as String,
      title: j['title'] as String,
      day: day,
      turns: [
        if (turns is List)
          for (final t in turns)
            if (ChatTurn.parse(t) case final ChatTurn x) x,
      ],
      linked: [
        if (linked is List)
          for (final x in linked)
            if (x is String) x,
      ],
    );
  }

  /// Bozuk kayıt sohbeti düşürür, uygulamayı durdurmaz.
  static List<Chat> parseAll(String? s) {
    if (s == null) return const [];
    try {
      final j = jsonDecode(s);
      return [
        if (j is List)
          for (final x in j)
            if (parse(x) case final Chat c) c,
      ];
    } on FormatException {
      return const [];
    }
  }
}
