/// Saatsiz takvim günü. Yaz saati geçişleri para hesabını kaydırmasın diye
/// bütün tarih işlemleri UTC gün sayısı üzerinden yapılır.
class Day implements Comparable<Day> {
  const Day._(this.number);

  factory Day(int year, int month, int day) => Day._(
        DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay,
      );

  /// Telefonun yerel saatindeki gün.
  factory Day.fromLocal(DateTime local) =>
      Day(local.year, local.month, local.day);

  factory Day.today() => Day.fromLocal(DateTime.now());

  static Day? tryParse(Object? iso) {
    if (iso is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
    if (m == null) return null;
    final y = int.parse(m[1]!);
    final mo = int.parse(m[2]!);
    final d = int.parse(m[3]!);
    if (y < 1970 || mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo)) {
      return null;
    }
    return Day(y, mo, d);
  }

  /// Ayda olmayan gün ayın son gününe çekilir (31 → 28 Şubat).
  static Day clamped(int year, int month, int day) {
    final y = year + (month - 1) ~/ 12;
    final m = (month - 1) % 12 + 1;
    final last = daysInMonth(y, m);
    return Day(y, m, day > last ? last : day);
  }

  static int daysInMonth(int year, int month) =>
      DateTime.utc(year, month + 1, 0).day;

  /// 1970-01-01'den beri geçen gün.
  final int number;

  DateTime get _utc => DateTime.fromMillisecondsSinceEpoch(
        number * Duration.millisecondsPerDay,
        isUtc: true,
      );

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// Biçimlendirme ve takvim seçici için yerel tarih.
  DateTime toLocal([int hour = 0]) => DateTime(year, month, day, hour);

  /// 0 pazar … 6 cumartesi (1970-01-01 perşembeydi).
  int get weekday => (number + 4) % 7;

  Day addDays(int days) => Day._(number + days);
  int daysUntil(Day other) => other.number - number;

  bool operator <(Day o) => number < o.number;
  bool operator <=(Day o) => number <= o.number;
  bool operator >(Day o) => number > o.number;
  bool operator >=(Day o) => number >= o.number;

  @override
  int compareTo(Day other) => number.compareTo(other.number);

  @override
  bool operator ==(Object other) => other is Day && other.number == number;

  @override
  int get hashCode => number.hashCode;

  @override
  String toString() => '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}
