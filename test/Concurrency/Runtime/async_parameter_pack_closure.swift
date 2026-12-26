// RUN: %target-run-simple-swift( -Onone -parse-as-library -target %target-swift-5.9-abi-triple) | %FileCheck %s
// RUN: %target-run-simple-swift( -O -parse-as-library -target %target-swift-5.9-abi-triple) | %FileCheck %s
// REQUIRES: executable_test
// REQUIRES: concurrency
// UNSUPPORTED: back_deployment_runtime || use_os_stdlib

// To find a captured value whose type is built from several packs, the partial
// apply forwarder of an async closure allocates pack metadata on the task
// allocator. It used to never free it, which aborted with "freed pointer was not
// the last allocation".

protocol P: Sendable {
  var name: String { get }
}
struct A: P { var name: String { "A" } }
struct B: P { var name: String { "B" } }

struct Failure: Error {}

struct Wrapper<each T: P>: Sendable {
  let items: (repeat each T)

  @inline(never)
  func names() -> String {
    var result = ""
    for item in repeat each items { result += item.name }
    return result
  }
}

func inTask<each T: P, each U: P>(
  _ t: (repeat each T), _ u: (repeat each U)
) async -> String {
  let wrapper = Wrapper(items: (repeat each t, repeat each u))
  let task = Task { @Sendable in wrapper.names() }
  return await task.value
}

@inline(never)
func call(_ fn: () async throws -> String) async rethrows -> String {
  await Task.yield()
  let result = try await fn()
  await Task.yield()
  return result
}

func suspending<each T: P, each U: P>(
  _ t: (repeat each T), _ u: (repeat each U)
) async -> String {
  let first = Wrapper(items: (repeat each t, repeat each u))
  let second = Wrapper(items: (repeat each u, repeat each t))
  let fn = { () async -> String in
    await Task.yield()
    let result = first.names()
    await Task.yield()
    return result + "-" + second.names()
  }
  // Call it twice, so that a leaked allocation of the first call is noticed.
  return await call(fn) + " " + call(fn)
}

func throwing<each T: P, each U: P>(
  _ fail: Bool, _ t: (repeat each T), _ u: (repeat each U)
) async -> String {
  let wrapper = Wrapper(items: (repeat each t, repeat each u))
  do {
    return try await call {
      await Task.yield()
      if fail { throw Failure() }
      return wrapper.names()
    }
  } catch {
    return "failure"
  }
}

@main struct Main {
  static func main() async {
    // CHECK: inTask: AAB
    print("inTask:", await inTask((A(), A()), B()))
    // CHECK: suspending: AAB-BAA AAB-BAA
    print("suspending:", await suspending((A(), A()), B()))
    // CHECK: throwing: AAB failure
    print("throwing:", await throwing(false, (A(), A()), B()),
          await throwing(true, (A(), A()), B()))
    // CHECK: done
    print("done")
  }
}
