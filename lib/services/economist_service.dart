import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config.dart';
import 'subscription_service.dart';

/// Önceki soru ya da cevap. [from]: bağlanan başka sohbetten geldiyse onun günü.
class Said {
  const Said(this.text, {required this.mine, this.from});
  final String? from;
  final String text;
  final bool mine;
}

class Answer {
  const Answer(this.text, [this.actions, this.math = false]);

  /// Tutar yerine `{free}` gibi adlar taşır; null: denetimi geçen bir cümle
  /// kurulamadı, uygulama kendi hesabını gösterir.
  final String? text;
  final Object? actions;

  /// Cevabın altında uygulamanın kendi hesabı gösterilsin.
  final bool math;
}

/// Soru hakkı doldu: günlük ya da aylık.
class AskLimit implements Exception {
  AskLimit({this.month = false});
  final bool month;
}

/// Cevap alınamadı: internet, sunucu ya da abonelik kanıtı.
class AskFailed implements Exception {
  AskFailed(this.why);
  final Object why;
  @override
  String toString() => 'AskFailed: $why';
}

/// Sorudan çıkan hesap isteklerini telefonda yapıp rakamları verir.
typedef Numbers = Map<String, Object?> Function(List<Object?> calc);

abstract class EconomistService {
  /// [records]: kayıt listesi, adlar olmadan. [home]: ana ekrandaki kısa söz.
  Future<Answer> ask({
    required String question,
    required String lang,
    required Map<String, Object?> records,
    required Numbers numbers,
    List<Said> past = const [],
    bool home = false,
  });
}

/// Kendi sunucumuz. Anahtar orada durur, uygulamada anahtar yoktur; sunucu
/// isteği Apple'ın imzaladığı abonelik belgesiyle kabul eder.
///
/// İki adım: önce ne istendiği anlaşılır, hesap telefonda yapılır, sonra cümle
/// kurulur. Sunucu hiçbir rakam üretmez.
class ServerEconomist implements EconomistService {
  ServerEconomist(this.subscription);
  final SubscriptionService subscription;

  @override
  Future<Answer> ask({
    required String question,
    required String lang,
    required Map<String, Object?> records,
    required Numbers numbers,
    List<Said> past = const [],
    bool home = false,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final proof = await subscription.proof();
      if (proof == null) throw AskFailed('proof');
      final base = <String, Object?>{
        'jws': proof,
        'lang': lang,
        'question': question,
        'past': [
          for (final s in past)
            {
              'mine': s.mine,
              'text': s.text,
              if (s.from != null) 'from': s.from,
            },
        ],
      };
      var calc = const <Object?>[];
      Object? ticket;
      if (!home) {
        final first = await _send(client, {
          ...base,
          'step': 1,
          'records': records,
        }).timeout(const Duration(seconds: 20));
        if (first['actions'] case final List<Object?> all
            when all.isNotEmpty) {
          return Answer(null, all);
        }
        if (first['calc'] case final List<Object?> all) calc = all;
        ticket = first['ticket'];
      }
      final last = await _send(client, {
        ...base,
        'step': 2,
        if (home) 'home': true,
        'ticket': ?ticket,
        ...numbers(calc),
      }).timeout(const Duration(seconds: 30));
      final text = last['answer'];
      return Answer(
          text is String && text.trim().isNotEmpty ? text : null,
          null,
          last['math'] == true);
    } on AskLimit {
      rethrow;
    } on AskFailed {
      rethrow;
    } catch (e) {
      debugPrint('Economist: ${e.runtimeType}');
      throw AskFailed(e.runtimeType);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, Object?>> _send(
      HttpClient client, Map<String, Object?> body) async {
    final request = await client.postUrl(Uri.parse(AppConfig.economistUrl));
    request.headers.contentType =
        ContentType('application', 'json', charset: 'utf-8');
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close();
    final json = jsonDecode(await utf8.decodeStream(response));
    if (response.statusCode == 429 && json is Map && json['error'] == 'limit') {
      throw AskLimit(month: json['month'] == true);
    }
    if (response.statusCode != 200 || json is! Map<String, Object?>) {
      throw AskFailed(response.statusCode);
    }
    return json;
  }
}
