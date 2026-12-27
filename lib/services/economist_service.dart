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
  final String text;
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

abstract class EconomistService {
  Future<Answer> ask({
    required String question,
    required String lang,
    required Map<String, Object?> facts,
    List<Said> past = const [],
  });
}

/// Kendi sunucumuz. Anahtar orada durur, uygulamada anahtar yoktur; sunucu
/// isteği Apple'ın imzaladığı abonelik belgesiyle kabul eder.
class ServerEconomist implements EconomistService {
  ServerEconomist(this.subscription);
  final SubscriptionService subscription;

  @override
  Future<Answer> ask({
    required String question,
    required String lang,
    required Map<String, Object?> facts,
    List<Said> past = const [],
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final proof = await subscription.proof();
      if (proof == null) throw AskFailed('proof');
      return await _send(client, {
        'jws': proof,
        'v': 2,
        'lang': lang,
        'question': question,
        'facts': facts,
        'past': [
          for (final s in past) {
              'mine': s.mine,
              'text': s.text,
              if (s.from != null) 'from': s.from,
            },
        ],
      }).timeout(const Duration(seconds: 30));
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

  Future<Answer> _send(HttpClient client, Map<String, Object?> body) async {
    final request = await client.postUrl(Uri.parse(AppConfig.economistUrl));
    request.headers.contentType =
        ContentType('application', 'json', charset: 'utf-8');
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    final json = jsonDecode(text);
    if (response.statusCode == 429 && json is Map && json['error'] == 'limit') {
      throw AskLimit(month: json['month'] == true);
    }
    if (response.statusCode != 200 ||
        json is! Map ||
        json['answer'] is! String ||
        (json['answer'] as String).trim().isEmpty) {
      throw AskFailed(response.statusCode);
    }
    return Answer(
        json['answer'] as String, json['actions'], json['math'] == true);
  }
}
