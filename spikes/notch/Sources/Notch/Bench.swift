import AppKit

func gpuTime() -> UInt64 {
  var data = task_power_info_v2()
  var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: data) / 4)
  let result = withUnsafeMutablePointer(to: &data) { ptr in
    ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
      task_info(mach_task_self_, task_flavor_t(TASK_POWER_INFO_V2), $0, &count)
    }
  }
  precondition(result == KERN_SUCCESS)
  return data.gpu_energy.task_gpu_utilisation
}

extension App {
  func bench() {
    forced = active
    set(args.contains("--idle") ? .idle : .recording)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
      self.intervals = []
      let before = clock()
      let gpu = gpuTime()
      let begin = CACurrentMediaTime()
      DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
        let elapsed = CACurrentMediaTime() - begin
        print(
          "seconds", elapsed, "cpu%",
          Double(clock() - before) / Double(CLOCKS_PER_SEC) / elapsed * 100, "GPU counter", gpu,
          gpuTime(), "fps", Double(self.intervals.count) / elapsed, "p99 ms",
          (self.intervals.isEmpty ? 0 : self.intervals.sorted()[self.intervals.count * 99 / 100])
            * 1000)
        NSApp.terminate(nil)
      }
    }
  }
}
