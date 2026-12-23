DateTime tripPassUntil(DateTime purchase, DateTime? tripDate) =>
    tripDate == null
    ? purchase.toUtc().add(const Duration(days: 60))
    : DateTime.utc(tripDate.year, tripDate.month, tripDate.day + 30);
