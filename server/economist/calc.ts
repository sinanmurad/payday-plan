// EKONOMİSTİN HESAP MAKİNESİ. Model "ne hesaplanacak" der, hesabı kod yapar.
// deno-lint-ignore-file no-explicit-any
export const CALCS = ["save", "reduce", "daily", "income", "newCost", "payExtra", "forecast", "math"];
const num = (v: unknown): number => typeof v === "number" && isFinite(v) ? v : 0;
const list = (v: unknown): any[] => Array.isArray(v) ? v : [];
const MONTH = 365 / 12;
const round = (v: number) => v >= 1000 ? Math.floor(v / 10) * 10 : Math.floor(v);

/** Borcun kaç ayda biteceği; ödeme faizi karşılamıyorsa null. */
export function months(owed: number, pay: number, yearly: number): number | null {
  let left = owed;
  for (let m = 1; m <= 600; m++) {
    left = left * (1 + yearly / 1200) - pay;
    if (left <= 0.5) return m;
    if (left >= owed && m > 1) return null;
  }
  return null;
}

/** Yalnızca sayı, + - * / ve parantez; başka hiçbir şey çalışmaz. */
export function math(text: string): number | null {
  const t = text.replace(/\s+/g, "").match(/\d+(?:\.\d+)?|[-+*/()]/g);
  if (!t || t.join("") !== text.replace(/\s+/g, "") || t.length > 40) return null;
  let i = 0;
  const atom = (): number => {
    if (t[i] === "(") {
      i++;
      const v = sum();
      if (t[i++] !== ")") throw 0;
      return v;
    }
    const v = Number(t[i++]);
    if (!isFinite(v)) throw 0;
    return v;
  };
  const product = (): number => {
    let v = atom();
    while (t[i] === "*" || t[i] === "/") v = t[i++] === "*" ? v * atom() : v / atom();
    return v;
  };
  const sum = (): number => {
    let v = product();
    while (t[i] === "+" || t[i] === "-") v = t[i++] === "+" ? v + product() : v - product();
    return v;
  };
  try {
    const v = sum();
    return i === t.length && isFinite(v) ? v : null;
  } catch {
    return null;
  }
}

/** [left]: bir ayın yazılmamış harcamalarına kalan para. */
export function compute(asked: unknown, f: any, left: number, money: (v: number) => string): string[] {
  const out: string[] = [];
  const until = Math.max(1, num(f.nextSalary?.daysLeft));
  const salary = num(f.nextSalary?.amount);
  const free = f.shortage ? 0 : num(f.safeToSpendUntilSalary);
  const a = (v: number) => money(round(v));
  const signed = (v: number) => v >= 0 ? `${a(v)} for all unlisted spending of a month` : `the month ${a(-v)} short`;
  // "O parayla krediyi" gibi zincir: önceki hesabın bulduğu aylık para.
  let freed = 0;
  for (const c of list(asked).slice(0, 4)) {
    let v = Math.abs(num(c?.amount));
    const n = Math.min(120, Math.max(0, Math.round(num(c?.months))));
    const find = (l: unknown) => list(l).find((x) => x.id === String(c?.item ?? "").replace(/[\[\]]/g, ""));
    if (c?.kind === "save") {
      const g = find(f.goals);
      const target = v || (g ? num(g.target) - num(g.saved) : 0);
      if (target <= 0) continue;
      let s = `SAVING ${a(target)}: `;
      if (n > 0) {
        const per = Math.ceil(target / n);
        s += `in ${n} months it takes ${money(per)} a month, about ${money(Math.ceil(per / MONTH))} a day. `;
        s += left <= 0 ? "NOT POSSIBLE now: the listed payments already take the whole salary."
          : per > left ? `NOT POSSIBLE in that time: only ${a(left)} a month is there for all unlisted spending.`
          : per * 2 <= left ? `POSSIBLE: it leaves ${a(left - per)} a month for all unlisted spending.`
          : `HARD: it leaves only ${a(left - per)} a month, ${a((left - per) / MONTH)} a day, for all unlisted spending.`;
      }
      if (left > 0) {
        const pace = left / 2;
        s += ` A realistic pace is half of the unlisted money, ${a(pace)} a month: that takes ${Math.ceil(target / round(pace))} months.`;
      }
      out.push(s);
    } else if (c?.kind === "reduce") {
      const x = find(f.living) ?? find(f.bills);
      if (!x) continue;
      const day = !x.per && x.repeats ? 0 : x.per === "day" ? num(x.amount) : x.per === "week" ? num(x.amount) / 7 : num(x.perMonth) / MONTH;
      const now = x.per ? day * MONTH : x.repeats === "monthly" ? num(x.amount) : 0;
      if (now <= 0) continue;
      const to = typeof c.amount === "number" ? v : 0;
      if (to >= num(x.amount)) continue;
      const saved = now * (1 - to / num(x.amount));
      freed += saved;
      out.push(`REDUCING [${x.id}] from ${money(num(x.amount))} to ${money(to)}${x.per ? ` a ${x.per}` : ""}: saves ${a(saved)} a month, ${a(saved * 12)} a year${n ? `, ${a(saved * n)} in ${n} months` : ""}.` +
        (x.paidFrom !== "account" ? " It is paid by card: the money appears as a lower card bill, so it is really saved only if the same amount is put aside or paid off the card." : ""));
    } else if (c?.kind === "daily" && v > 0) {
      const lasts = Math.floor(free / v);
      // Günlük giderlerini kartla ödeyenin hesabı şimdi azalmaz; para yine gider.
      const costs = list(f.living);
      const byCard = costs.length > 0 && costs.every((x) => x.paidFrom && x.paidFrom !== "account");
      out.push(`SPENDING ${money(v)} A DAY on unlisted things: until the salary (${until} days) that is ${a(v * until)}; ` +
        (lasts >= until ? `it fits. ` + (byCard ? `This person pays everyday costs by card: the account does not go down now, the ${a(v * until)} is added to the card and has to be paid later. So ${a(free - v * until)} of the money in the account is really theirs. Say it exactly so; never say both that the money leaves the account and that it does not.` : `${a(free - v * until)} of the free money is still there on salary day.`) : `it does NOT fit, the free money of ${a(free)} is used up after ${lasts} days.`) +
        ` In a normal month it is ${a(v * MONTH)}; that leaves ${left - v * MONTH >= 0 ? `${a(left - v * MONTH)} that can really be saved` : `the month ${a(v * MONTH - left)} short`}.`);
    } else if (c?.kind === "income" && v > 0 && salary > 0) {
      freed += Math.max(0, v - salary);
      out.push(`SALARY ${money(v)} instead of ${money(salary)}: ${a(Math.abs(v - salary))} ${v >= salary ? "more" : "less"} a month, ${a(Math.abs(v - salary) * 12)} a year. It leaves ${signed(left + v - salary)} (now ${signed(left)}).`);
    } else if (c?.kind === "newCost" && v > 0) {
      out.push(`NEW COST ${money(v)} A MONTH${n ? ` for ${n} months, ${a(v * n)} in total` : `, ${a(v * 12)} a year`}: leaves ${signed(left - v)} (now ${signed(left)}). ` +
        (f.shortage || left - v < 0 ? "Verdict NO." : v * 2 <= left ? "Verdict YES." : "Verdict TIGHT."));
    } else if (c?.kind === "payExtra" && (v > 0 || freed > 0)) {
      const same = !v;
      if (same) v = round(freed);
      const d = find(f.debts);
      if (!d) continue;
      const rate = num(d.yearlyRatePercent);
      const was = months(num(d.owed), num(d.payment), rate), will = months(num(d.owed), num(d.payment) + v, rate);
      if (!will) continue;
      out.push(`PAYING ${money(v)} MORE A MONTH on [${d.id}]: it ends in ${will} months${was ? ` instead of ${was}` : ""}. ${same ? "This is exactly the money freed above" : `It leaves ${signed(left - v)}`}.` +
        (was && !same ? ` Putting the same ${money(v)} aside for those ${was} months instead makes ${a(v * was)}, but the debt then runs the full ${was} months.` : "") +
        (rate ? "" : " No interest rate is entered, so the interest saved is unknown."));
    } else if (c?.kind === "forecast") {
      const m = n || 6;
      let s = `NEXT ${m} MONTHS: the listed payments leave ${signed(left)}, ${a(Math.abs(left) * m)} ${left >= 0 ? "" : "short "}in ${m} months.`;
      if (left > 0) s += ` Saving a quarter of it, ${a(left / 4)} a month, makes ${a(round(left / 4) * m)}; half makes ${a(round(left / 2) * m)}. Nothing is saved by itself.`;
      for (const d of list(f.debts)) {
        const e = months(num(d.owed), num(d.payment), num(d.yearlyRatePercent));
        if (e && e > m && !num(d.yearlyRatePercent)) s += ` [${d.id}] is down to ${money(num(d.owed) - num(d.payment) * m)} by then.`;
        if (e && e <= m) s += ` [${d.id}] ends in ${e} months; then ${money(num(d.payment))} a month becomes free.`;
      }
      for (const k of list(f.cards)) {
        if (num(k.debtGrowsPerMonth) > 0) s += ` At this pace the debt of [${k.id}] is ${a(num(k.debtGrowsPerMonth) * m)} higher.`;
      }
      out.push(s);
    } else if (c?.kind === "math") {
      const r = typeof c.expression === "string" ? math(c.expression) : null;
      if (r !== null) out.push(`${c.expression} = ${Number.isInteger(r) ? r : Math.round(r * 100) / 100}`);
    }
  }
  return out;
}
