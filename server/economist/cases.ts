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

export const CASES: [string, string, string, any][] = [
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
