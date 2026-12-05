/// 练习领域层统一时间抽象，避免直接调用 `DateTime.now()`。
abstract interface class PracticeClock {
  DateTime nowUtc();
  DateTime nowLocal();
}

class SystemPracticeClock implements PracticeClock {
  const SystemPracticeClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  DateTime nowLocal() => DateTime.now();
}

class FixedPracticeClock implements PracticeClock {
  FixedPracticeClock(this.instant);

  DateTime instant;

  void advance(Duration duration) {
    instant = instant.add(duration);
  }

  @override
  DateTime nowUtc() => instant.toUtc();

  @override
  DateTime nowLocal() => instant.toLocal();
}
