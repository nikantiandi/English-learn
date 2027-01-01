import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart' show calloc;
import 'package:win32/win32.dart';

const int _jobObjectLimitBreakawayOk = 0x00000800;
const int _jobObjectLimitKillOnJobClose = 0x00002000;

final class _JobObjectBasicLimitInformation extends Struct {
  @Int64()
  external int perProcessUserTimeLimit;

  @Int64()
  external int perJobUserTimeLimit;

  @Uint32()
  external int limitFlags;

  @IntPtr()
  external int minimumWorkingSetSize;

  @IntPtr()
  external int maximumWorkingSetSize;

  @Uint32()
  external int activeProcessLimit;

  @IntPtr()
  external int affinity;

  @Uint32()
  external int priorityClass;

  @Uint32()
  external int schedulingClass;
}

final class _IoCounters extends Struct {
  @Uint64()
  external int readOperationCount;

  @Uint64()
  external int writeOperationCount;

  @Uint64()
  external int otherOperationCount;

  @Uint64()
  external int readTransferCount;

  @Uint64()
  external int writeTransferCount;

  @Uint64()
  external int otherTransferCount;
}

final class _JobObjectExtendedLimitInformation extends Struct {
  external _JobObjectBasicLimitInformation basicLimitInformation;
  external _IoCounters ioInfo;

  @IntPtr()
  external int processMemoryLimit;

  @IntPtr()
  external int jobMemoryLimit;

  @IntPtr()
  external int peakProcessMemoryUsed;

  @IntPtr()
  external int peakJobMemoryUsed;
}

/// 将桌面端派生的 Python / FFmpeg 等后台子进程绑定到 Windows Job Object
/// （`JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`），确保主进程异常闪退或被任务管理器强杀时，
/// 操作系统内核立即回收全部子进程及其孙进程，不残留孤立进程或数 GB 显存占用。
class WindowsProcessJobGuard {
  WindowsProcessJobGuard._();

  static final WindowsProcessJobGuard instance = WindowsProcessJobGuard._();

  /// 创建独立实例（用于单元测试验证 Job 生命周期与关闭回收）。
  factory WindowsProcessJobGuard.createForTesting() =>
      WindowsProcessJobGuard._();

  HANDLE? _jobHandle;
  bool _initFailed = false;
  bool _disposed = false;

  bool get isSupported => Platform.isWindows;
  bool get isActive => _jobHandle != null;

  static bool _isValidHandle(HANDLE handle) =>
      !handle.isNull && handle != INVALID_HANDLE_VALUE;

  HANDLE? _ensureJobHandle() {
    if (!Platform.isWindows || _disposed || _initFailed) return null;
    if (_jobHandle != null) return _jobHandle;

    final created = CreateJobObject(null, null);
    if (!_isValidHandle(created.value)) {
      _initFailed = true;
      return null;
    }
    final handle = created.value;

    final info = calloc<_JobObjectExtendedLimitInformation>();
    try {
      info.ref.basicLimitInformation.limitFlags =
          _jobObjectLimitKillOnJobClose | _jobObjectLimitBreakawayOk;
      final configured = SetInformationJobObject(
        handle,
        JobObjectExtendedLimitInformation,
        info,
        sizeOf<_JobObjectExtendedLimitInformation>(),
      );
      if (!configured.value) {
        CloseHandle(handle);
        _initFailed = true;
        return null;
      }
      _jobHandle = handle;
      return handle;
    } finally {
      calloc.free(info);
    }
  }

  /// 将指定 PID 的子进程纳入当前 Job Object；失败时静默返回 `false`，不阻断任务启动。
  bool attachProcess(int pid) {
    if (!Platform.isWindows || _disposed || pid <= 0) return false;
    final job = _ensureJobHandle();
    if (job == null) return false;

    final access = PROCESS_ACCESS_RIGHTS(
      PROCESS_SET_QUOTA | PROCESS_TERMINATE,
    );
    final opened = OpenProcess(access, false, pid);
    if (!_isValidHandle(opened.value)) {
      return false;
    }
    final processHandle = opened.value;
    try {
      final assigned = AssignProcessToJobObject(job, processHandle);
      return assigned.value;
    } finally {
      CloseHandle(processHandle);
    }
  }

  /// 关闭 Job Object 句柄（会立即终止已绑定的全部子进程，仅用于测试或显式销毁）。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final handle = _jobHandle;
    _jobHandle = null;
    if (handle != null && _isValidHandle(handle)) {
      CloseHandle(handle);
    }
  }
}
