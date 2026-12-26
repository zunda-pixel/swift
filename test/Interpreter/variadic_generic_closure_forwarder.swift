// RUN: %target-run-simple-swift(-Onone -target %target-swift-5.9-abi-triple) | %FileCheck %s
// RUN: %target-run-simple-swift(-O -target %target-swift-5.9-abi-triple) | %FileCheck %s
// REQUIRES: executable_test

// The partial apply forwarder of the closure passes a pack that it allocated on
// its stack. It used to do that in a tail call, so the callee read the pack from
// a stack frame that was already gone.

@inline(never)
func clobberStack(_ n: Int) -> Int {
  withUnsafeTemporaryAllocation(of: Int.self, capacity: 64) { buffer in
    for i in 0..<64 { buffer[i] = n &+ i }
    return buffer[3]
  }
}

@inline(never)
func describe<each T>(_ n: Int, _ type: (repeat each T).Type) -> String {
  var result = "\(clobberStack(n))"
  for element in repeat (each T).self { result += " \(element)" }
  return result
}

// This has to be inlined at -Onone as well, so that the closure is applied to a
// concrete pack.
@_transparent
func makeClosure<each T>(
  _ n: Int, _ type: (repeat each T).Type
) -> () -> String {
  return { describe(n, type) }
}

@inline(never)
func concrete(_ n: Int) -> () -> String {
  makeClosure(n, (Int, String).self)
}

// CHECK: 11 Int String
print(concrete(8)())
