// RUN: %target-run-simple-swift( -Onone -target %target-swift-5.9-abi-triple) | %FileCheck %s
// RUN: %target-run-simple-swift( -O -target %target-swift-5.9-abi-triple) | %FileCheck %s
// REQUIRES: executable_test
// REQUIRES: concurrency
// UNSUPPORTED: back_deployment_runtime || use_os_stdlib

// https://github.com/swiftlang/swift/issues/95815
//
// Building a pack for an async callee allocates pack metadata on the task
// allocator. It used to be allocated after the callee's async context but freed
// after it as well, which aborted with "freed pointer was not the last
// allocation".

protocol P {
  associatedtype A
  var a: A { get }
}

struct S: P {
  var a: String { "s" }
}

struct Failure: Error {}

@inline(never)
func count<each T>(_ value: repeat each T) async -> Int {
  await Task.yield()
  var result = 0
  for _ in repeat each value { result += 1 }
  return result
}

@inline(never)
func countTypes<each T>(_ type: (repeat each T).Type) async -> Int {
  await Task.yield()
  var result = 0
  for _ in repeat (each T).self { result += 1 }
  return result
}

@inline(never)
func countConforming<each T: P>(_ value: repeat each T) async -> Int {
  await count(repeat (each value).a)
}

@inline(never)
func countOrThrow<each T>(
  _ fail: Bool, _ value: repeat each T
) async throws -> Int {
  await Task.yield()
  if fail { throw Failure() }
  return await count(repeat each value)
}

func prepend<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) async -> Int {
  await count(first, repeat each rest)
}

func prependConcrete<each Rest>(_ rest: repeat each Rest) async -> Int {
  await count(1, repeat each rest)
}

func wrap<each Rest>(_ rest: repeat each Rest) async -> Int {
  await count(repeat [each rest])
}

func prependType<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) async -> Int {
  await countTypes((First, repeat each Rest).self)
}

func prependConforming<First: P, each Rest: P>(
  _ first: First, _ rest: repeat each Rest
) async -> Int {
  await countConforming(first, repeat each rest)
}

func prependTwice<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) async -> Int {
  let one = await count(first, repeat each rest)
  let two = await count(first, first, repeat each rest)
  return one + two
}

func prependThrowing<First, each Rest>(
  _ fail: Bool, _ first: First, _ rest: repeat each Rest
) async -> Int {
  do {
    return try await countOrThrow(fail, first, repeat each rest)
  } catch {
    return -1
  }
}

// CHECK: prepend: 2 1
print("prepend:", await prepend(1, "a"), await prepend(1))
// CHECK: prependConcrete: 2
print("prependConcrete:", await prependConcrete("a"))
// CHECK: wrap: 2
print("wrap:", await wrap(1, "a"))
// CHECK: prependType: 3
print("prependType:", await prependType(1, "a", 2.0))
// CHECK: prependConforming: 3
print("prependConforming:", await prependConforming(S(), S(), S()))
// CHECK: prependTwice: 5
print("prependTwice:", await prependTwice(1, "a"))
// CHECK: prependThrowing: 2 -1
print("prependThrowing:", await prependThrowing(false, 1, "a"),
      await prependThrowing(true, 1, "a"))
// CHECK: done
print("done")
