/// Local calendar date of [d] (time stripped, same timezone as [d]).
/// Comparing these never relies on Duration differences, so it is DST-safe.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// `YYYY-MM-DD` of [d]'s own calendar date, with no timezone conversion.
String dateOnlyString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
