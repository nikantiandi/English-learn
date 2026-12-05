/// 领域层唯一的时间入口。领域代码不得直接调用 DateTime.now()。
abstract interface class Clock {
  DateTime nowUtc();
  DateTime nowLocal();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  DateTime nowLocal() => DateTime.now();
}

class FixedClock implements Clock {
  FixedClock(this.instant);

  DateTime instant;

  void advance(Duration duration) {
    instant = instant.add(duration);
  }

  @override
  DateTime nowUtc() => instant.toUtc();

  @override
  DateTime nowLocal() => instant.toLocal();
}