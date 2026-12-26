import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/chats.dart';
import 'package:payday_plan/engine/day.dart';

void main() {
  const turn = ChatTurn(
    question: 'kira?',
    raw: '[B1] ve [C1] ve [B9]',
    text: 'Kira ve Kart',
    refs: {'B1': 'kira', 'C1': 'k1'},
  );

  test('eski kodlar bugünkü kayda çevrilir, silinen kayıt kodsuz kalır', () {
    expect(turn.recoded({'kira': 'B3', 'baska': 'B1'}), '[B3] ve (—) ve (—)');
  });

  test('sohbet kayda gidip aynı döner; bozuk kayıt uygulamayı durdurmaz', () {
    final c = Chat(id: 'a', title: 't', day: Day(2026, 12, 26), linked: ['b'])
        .adding(turn, Day(2026, 12, 27));
    final back = Chat.parseAll(jsonEncode([c.toJson(), 5, {'id': 1}])).single;
    expect(jsonEncode(back.toJson()), jsonEncode(c.toJson()));
    expect(back.day, Day(2026, 12, 27));
    expect(Chat.parseAll('{bozuk'), isEmpty);
    expect(Chat.parseAll(null), isEmpty);
  });

  test('uzun sohbet ve uzun başlık sınırlıdır', () {
    var c = Chat(id: 'a', title: 't', day: Day(2026, 12, 26));
    for (var i = 0; i < 70; i++) {
      c = c.adding(turn, Day(2026, 12, 26));
    }
    expect(c.turns, hasLength(Chat.maxTurns));
    expect(Chat.titleOf('a' * 100).runes, hasLength(60));
  });
}
