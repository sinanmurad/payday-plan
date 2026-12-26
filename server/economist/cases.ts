// Uydurma ev bütçeleri ve sorular; gerçek kişi verisi yoktur.
// deno-lint-ignore-file no-explicit-any
const good = {
  today: "2026-12-26", currency: "TRY", writeMoneyLike: "₺1.234", inAccount: 35000,
  nextSalary: { date: "2027-01-18", daysLeft: 23, amount: 80000, repeats: "monthly" },
  safeToSpendUntilSalary: 35000, safeToSpendToday: 1521,
  typicalMonth: { comesIn: 80000, billsFromAccount: 7500, livingFromAccount: 7000, cardPayments: 31400, debtPayments: 3200, leftOver: 30900, health: "good" },
  bills: [{ id: "B1", amount: 7500, repeats: "monthly", next: "2027-01-20", paidFrom: "account" },
    { id: "B2", amount: 1200, repeats: "monthly", next: "2027-01-07", paidFrom: "C1" }],
  cards: [{ id: "C1", limit: 90000, available: 41000, paidPerMonth: 20000 }, { id: "C2", limit: 40000, available: 3500, paidPerMonth: 11400 }],
  living: [{ id: "L1", type: "smoking", amount: 130, per: "day", perMonth: 3954, paidFrom: "account" },
    { id: "L2", type: "transport", amount: 100, per: "day", perMonth: 3041, paidFrom: "account" },
    { id: "L3", type: "food", amount: 2500, per: "week", perMonth: 10863, paidFrom: "a card" }],
  debts: [{ id: "D1", owed: 38400, payment: 3200, next: "2027-01-25" }],
  goals: [], otherIncome: [], spentLast7Days: { food: 2100, eatingOut: 900 }, spentLast30Days: { food: 9800, eatingOut: 3400 },
};
const bad = {
  ...good, inAccount: 6200, nextSalary: { date: "2027-01-05", daysLeft: 10, amount: 42000, repeats: "monthly" },
  safeToSpendUntilSalary: 0, safeToSpendToday: 0,
  shortage: { amount: 3300, before: "2027-01-05" },
  typicalMonth: { comesIn: 42000, billsFromAccount: 21500, livingFromAccount: 9000, cardPayments: 14000, debtPayments: 0, leftOver: -2500, health: "deficit" },
  possibleCuts: [{ id: "L1", to: 48, savesPerMonth: 2500 }],
  bills: [{ id: "B1", amount: 9500, repeats: "monthly", next: "2026-12-30", paidFrom: "account" }, { id: "B2", amount: 12000, repeats: "monthly", next: "2027-01-08", paidFrom: "account" }],
  cards: [{ id: "C1", limit: 60000, available: 2000, paidPerMonth: 14000, debtGrowsPerMonth: 1800 }],
  debts: [],
};
const buy = (f: any, amount: number, verdict: string, after: number, more = {}) =>
  ({ ...f, check: { ifSpentTodayFromAccount: amount, verdict, dailyBefore: f.safeToSpendToday, dailyAfter: after, ...more } });
const usd = JSON.parse(JSON.stringify(good).replaceAll("₺1.234", "$1,234").replaceAll("TRY", "USD"));
const eur = JSON.parse(JSON.stringify(bad).replaceAll("₺1.234", "1.234 €").replaceAll("TRY", "EUR"));

// Günlük giderleri kartla ödeyen, hesabı dolu görünen kişi.
const me = {
  ...good,
  typicalMonth: { comesIn: 80000, billsFromAccount: 7500, livingFromAccount: 0, cardPayments: 35000, debtPayments: 3200, leftOver: 34300, health: "good" },
  living: [{ id: "L1", type: "smoking", amount: 130, per: "day", perMonth: 3954, paidFrom: "a card" },
    { id: "L2", type: "transport", amount: 100, per: "day", perMonth: 3041, paidFrom: "a card" },
    { id: "L3", type: "eatingOut", amount: 500, per: "day", perMonth: 15208, paidFrom: "a card" }],
  spentLast7Days: {}, spentLast30Days: {},
};
const lived = {
  ...me, spentLast7Days: { eatingOut: 4200, food: 1800 }, spentLast30Days: { eatingOut: 11900, food: 6100, clothes: 2400 },
  habits: { daysWithRecords: 21, weekendPerDay: 1450, weekdayPerDay: 610, previous7Days: 3900, cardShare: 82,
    realVersusListed: [{ type: "eatingOut", listedPerMonth: 15208, recordedIn30Days: 11900 }], savedPerPeriod: 0 },
};

export const CASES: [string, string, string, any][] = [
  ["k1", "tr", "yaza kadar tatile 60000 biriktirmek istiyorum olur mu", buy(me, 60000, "no", 0)],
  ["k2", "tr", "sigarayı bıraksam bir yılda ne olur", me],
  ["k3", "tr", "günde 700 harcarsam maaşa yeter mi", buy(me, 700, "yes", 1490)],
  ["k4", "tr", "maaşım 95000 olsa ne değişir", buy(me, 95000, "no", 0)],
  ["k5", "tr", "6 ay sonra durumum ne olur", me],
  ["k6", "tr", "krediye ayda 5000 fazla ödesem mi yoksa kenara mı koysam", buy(me, 5000, "yes", 1300)],
  ["k7", "tr", "karta asgari ödeme yapsam ne olur", me],
  ["k8", "tr", "dışarıda yemeği günde 300e indirsem o parayla krediyi ne kadar erken bitiririm", me],
  ["k9", "tr", "param hiç birikmiyor çok yoruldum", me],
  ["k10", "en", "Can I save $30,000 in 4 months?", buy({ ...me, writeMoneyLike: "$1,234", currency: "USD" }, 30000, "tight", 200)],
  ["k11", "de", "Was wäre, wenn ich mit dem Rauchen aufhöre?", { ...me, writeMoneyLike: "1.234 €", currency: "EUR" }],
  ["m1", "tr", "Bu ay nasıl gidiyorum?", me],
  ["m2", "tr", "hesabımda 35000 var maaşa 23 gün var iyi miyim", buy(me, 35000, "no", 0)],
  ["m3", "tr", "Harcama alışkanlığım nasıl?", me],
  ["m4", "tr", "Ne kadar biriktirebilirim?", me],
  ["h1", "tr", "Harcama alışkanlığım nasıl?", lived],
  ["h2", "tr", "Bugün bilmem gereken en önemli şey ne?", lived],
  ["h3", "en", "What is the most important thing for me today?", lived],
  ["g1", "tr", "Bu ay nasıl gidiyorum?", good],
  ["g2", "tr", "Nereden kısabilirim?", good],
  ["g3", "tr", "Önce hangi ödemeyi yapayım?", good],
  ["g4", "tr", "20000 liralık telefon alsam olur mu?", buy(good, 20000, "tight", 652)],
  ["g5", "tr", "Krediyi erken kapatayım mı?", { ...good, questionIsAbout: ["D1"] }],
  ["g6", "tr", "aylık 4000 taksitle araba alsam?", buy(good, 4000, "yes", 1347)],
  ["g7", "tr", "ikinci kartın limitini 12000 yap", buy(good, 12000, "yes", 1000)],
  ["g8", "tr", "altın mı alayım dolar mı", good],
  ["b1", "tr", "Bu ay nasıl gidiyorum?", bad],
  ["b2", "tr", "Önce hangi ödemeyi yapayım?", bad],
  ["b3", "tr", "maaşa kadar nasıl dayanırım", bad],
  ["b4", "tr", "10000 liraya tatile gideyim mi?", buy(bad, 10000, "no", 0, { causesShortage: 13300 })],
  ["e1", "en", "Where can I cut back?", usd],
  ["e2", "en", "Can I buy a $20,000 phone?", buy(usd, 20000, "tight", 652)],
  ["d1", "de", "Wie läuft mein Monat?", eur],
  ["a1", "ar", "أي دفعة تأتي أولًا؟", { ...good, writeMoneyLike: "1,234 ر.س", currency: "SAR" }],
  ["j1", "ja", "どこを減らせる？", { ...good, writeMoneyLike: "¥1,234", currency: "JPY" }],
];
