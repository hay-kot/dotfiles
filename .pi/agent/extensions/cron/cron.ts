// parseCron supports numbers, `*`, ranges `a-b`, steps `*/n` and `a-b/n`, and
// comma lists. Day-of-week takes 0-7 (0 and 7 are Sunday). When both day
// fields are restricted a day matches either, as in cron(8).
export function parseCron(expr: string): (d: Date) => boolean {
  const fields = expr.trim().split(/\s+/);
  if (fields.length !== 5)
    throw new Error(`cron needs 5 fields, got ${fields.length}: ${expr}`);
  const [min, hour, dom, mon, dow] = [
    parseField(fields[0], 0, 59),
    parseField(fields[1], 0, 23),
    parseField(fields[2], 1, 31),
    parseField(fields[3], 1, 12),
    parseField(fields[4], 0, 7),
  ];
  if (dow.set.has(7)) dow.set.add(0);
  return (d) => {
    if (
      !min.set.has(d.getMinutes()) ||
      !hour.set.has(d.getHours()) ||
      !mon.set.has(d.getMonth() + 1)
    )
      return false;
    const domOk = dom.set.has(d.getDate());
    const dowOk = dow.set.has(d.getDay());
    if (dom.any && dow.any) return true;
    if (dom.any) return dowOk;
    if (dow.any) return domOk;
    return domOk || dowOk;
  };
}

function parseField(
  field: string,
  lo: number,
  hi: number,
): { set: Set<number>; any: boolean } {
  const set = new Set<number>();
  for (const part of field.split(",")) {
    const [range, stepText] = part.split("/");
    const step = stepText === undefined ? 1 : Number(stepText);
    if (!Number.isInteger(step) || step < 1)
      throw new Error(`bad cron step: ${part}`);
    let from = lo;
    let to = hi;
    if (range !== "*") {
      const [a, b] = range.split("-");
      from = Number(a);
      to = b === undefined ? (stepText === undefined ? from : hi) : Number(b);
    }
    if (
      !Number.isInteger(from) ||
      !Number.isInteger(to) ||
      from < lo ||
      to > hi ||
      from > to
    )
      throw new Error(`bad cron field: ${part}`);
    for (let v = from; v <= to; v += step) set.add(v);
  }
  return { set, any: field === "*" };
}
