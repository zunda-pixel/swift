// RUN: %target-swift-frontend -emit-irgen -Onone -parse-as-library -module-name main %s -target %target-swift-5.9-abi-triple | %FileCheck %s
// REQUIRES: concurrency

// https://github.com/swiftlang/swift/issues/95815
//
// The metadata pack built for the call outlives the call, so the callee's async
// context, which is freed as soon as the call returns, has to be allocated after
// it.

public func inner<each T>(_ value: repeat each T) async {}

// CHECK-LABEL: define {{.*}} void @"$s4main5outeryyx_q_q_QptYaRv_r0_lF"(
// CHECK:       [[CONTEXT_SIZE:%.*]] = load i32, ptr getelementptr inbounds {{.*}} @"$s4main5inneryyxxQpYaRvzlFTu"
// CHECK:       [[PACK:%.*]] = call swiftcc ptr @swift_task_alloc(
// CHECK:       [[CONTEXT:%.*]] = call swiftcc ptr @swift_task_alloc(
// CHECK:       @llvm.coro.suspend.async{{.*}} @"$s4main5inneryyxxQpYaRvzlF", ptr [[CONTEXT]], {{.*}}, ptr [[PACK]])
// CHECK-NOT:   @swift_task_dealloc
// CHECK:       call swiftcc void @swift_task_dealloc(ptr [[CONTEXT]])
// CHECK-NOT:   @swift_task_dealloc
// CHECK:       call swiftcc void @swift_task_dealloc(ptr [[PACK]])
// CHECK:       {{^}}}
public func outer<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) async {
  await inner(first, repeat each rest)
}
