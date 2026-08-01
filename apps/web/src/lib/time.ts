// Editorial "day" for Al-Shaheen is the Gulf calendar day (Asia/Riyadh, UTC+3),
// NOT the server's UTC day. The build runs at 00:00 Gulf and publish at 03:00 Gulf;
// computing the date in UTC would put them on different calendar days and break the
// publish lookup. Always derive issue_date and the publish target via gulfDate().
export function gulfDate(d: Date = new Date()): string {
  // en-CA formats as YYYY-MM-DD; timeZone shifts to the Gulf wall-clock date.
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Riyadh",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(d);
}
