// RUN: %target-run-simple-swift( -Onone -parse-as-library -target %target-swift-5.9-abi-triple) | %FileCheck %s
// RUN: %target-run-simple-swift( -O -parse-as-library -target %target-swift-5.9-abi-triple) | %FileCheck %s
// REQUIRES: executable_test
// REQUIRES: concurrency
// UNSUPPORTED: back_deployment_runtime || use_os_stdlib

// The async version of Interpreter/variadic_generic_closure_substituted_pack.swift.

final class Tracked: CustomStringConvertible {
  let id: Int
  init(_ id: Int) { self.id = id }
  deinit { print("deinit \(id)") }
  var description: String { "Tracked(\(id))" }
}

@_transparent
func makeTypes<each T>(
  _ n: Int, _ type: (repeat each T).Type
) -> () async -> String {
  return {
    await Task.yield()
    var result = "\(n)"
    for element in repeat (each T).self { result += " \(element)" }
    return result
  }
}

@_transparent
func makeValues<each T>(_ values: repeat each T) -> () async -> String {
  return {
    await Task.yield()
    var result = ""
    for value in repeat each values { result += "[\(value)]" }
    return result
  }
}

@inline(never)
func types<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> () async -> String {
  makeTypes(7, (First, repeat each Rest).self)
}

@inline(never)
func values<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> () async -> String {
  makeValues(first, repeat each rest)
}

@main struct Main {
  static func main() async {
    // Call it twice, so that a leaked task allocation of the first call is
    // noticed.
    let fn = types(1, "a", 2.0)
    // CHECK: 7 Int String Double
    print(await fn())
    // CHECK-NEXT: 7 Int String Double
    print(await fn())

    // CHECK-NEXT: [Tracked(1)][a][Tracked(2)]
    // CHECK-NEXT: [Tracked(1)][a][Tracked(2)]
    // CHECK-NEXT: deinit 1
    // CHECK-NEXT: deinit 2
    do {
      let fn = values(Tracked(1), "a", Tracked(2))
      print(await fn())
      print(await fn())
    }
    // CHECK-NEXT: done
    print("done")
  }
}
