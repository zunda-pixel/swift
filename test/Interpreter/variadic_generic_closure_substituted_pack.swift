// RUN: %target-run-simple-swift(-Onone -target %target-swift-5.9-abi-triple) | %FileCheck %s
// RUN: %target-run-simple-swift(-O -target %target-swift-5.9-abi-triple) | %FileCheck %s
// REQUIRES: executable_test

// The context of a closure or a box stores the generic arguments of the closure.
// This used to crash the compiler if a pack parameter was substituted with a
// pack that isn't just a forwarded pack parameter of the caller.

// The functions that create the closures have to be inlined at -Onone as well,
// so that the closures are applied to such packs.

final class Tracked: CustomStringConvertible {
  let id: Int
  init(_ id: Int) { self.id = id }
  deinit { print("deinit \(id)") }
  var description: String { "Tracked(\(id))" }
}

@_transparent
func makeTypes<each T>(
  _ n: Int, _ type: (repeat each T).Type
) -> () -> String {
  return {
    var result = "\(n)"
    for element in repeat (each T).self { result += " \(element)" }
    return result
  }
}

@_transparent
func makeValues<each T>(_ values: repeat each T) -> () -> String {
  return {
    var result = ""
    for value in repeat each values { result += "[\(value)]" }
    return result
  }
}

@inline(never)
func types<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> () -> String {
  makeTypes(7, (First, repeat each Rest).self)
}

@inline(never)
func scalarTypes<A, B>(_ a: A, _ b: B) -> () -> String {
  makeTypes(8, (A, B).self)
}

// CHECK: 7 Int String Double
print(types(1, "a", 2.0)())
// CHECK: 8 Int String
print(scalarTypes(1, "a")())

// The layout of the context depends on the components of the pack, which are also
// needed to destroy it.

@inline(never)
func values<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> () -> String {
  makeValues(first, repeat each rest)
}

struct Wrapper<T>: CustomStringConvertible {
  var value: T
  var description: String { "Wrapper(\(value))" }
}

@inline(never)
func patternValues<each T>(_ values: repeat each T) -> () -> String {
  makeValues(repeat Wrapper(value: each values))
}

// CHECK: [Tracked(1)][a][Tracked(2)]
// CHECK-NEXT: deinit 1
// CHECK-NEXT: deinit 2
do {
  let fn = values(Tracked(1), "a", Tracked(2))
  print(fn())
}
// CHECK-NEXT: [Wrapper(Tracked(3))][Wrapper(b)]
// CHECK-NEXT: deinit 3
do {
  let fn = patternValues(Tracked(3), "b")
  print(fn())
}

struct Values<each T> {
  let values: (repeat each T)
}

@_transparent
func makeStruct<each T>(_ values: Values<repeat each T>) -> () -> String {
  return {
    var result = ""
    for value in repeat each values.values { result += "[\(value)]" }
    return result
  }
}

@inline(never)
func twoPacks<each T, each U>(
  _ t: (repeat each T), _ u: (repeat each U)
) -> () -> String {
  makeStruct(Values(values: (repeat each t, repeat each u)))
}

// CHECK-NEXT: [Tracked(4)][1][c][Tracked(5)]
// CHECK-NEXT: deinit 4
// CHECK-NEXT: deinit 5
do {
  let fn = twoPacks((Tracked(4), 1), ("c", Tracked(5)))
  print(fn())
}

// The components can have conformances, and they can be local archetypes.

protocol P {
  associatedtype Next: P
  var next: Next { get }
  var name: String { get }
}
struct X: P {
  var next: Y { Y() }
  var name: String { "X" }
}
struct Y: P {
  var next: X { X() }
  var name: String { "Y" }
}

@_transparent
func makeNames<each T: P>(_ values: repeat each T) -> () -> String {
  return {
    var result = ""
    for value in repeat each values {
      result += value.name + value.next.name + " "
    }
    return result
  }
}

@inline(never)
func names<First: P, each Rest: P>(
  _ first: First, _ rest: repeat each Rest
) -> () -> String {
  makeNames(first, first.next, repeat each rest)
}

@inline(never)
func elementNames<each T: P>(_ values: repeat each T) -> [() -> String] {
  var result: [() -> String] = []
  for value in repeat each values {
    result.append(makeNames(value, X(), repeat each values))
  }
  return result
}

// CHECK-NEXT: XY YX YX XY
print(names(X(), Y(), X())())
// CHECK-NEXT: XY XY XY YX
// CHECK-NEXT: YX XY XY YX
for fn in elementNames(X(), Y()) { print(fn()) }

// A closure that doesn't escape has its context on the stack.

@inline(never)
func call(_ fn: () -> String) -> String { fn() }

@_transparent
func callWithTypes<each T>(_ n: Int, _ type: (repeat each T).Type) -> String {
  call {
    var result = "\(n)"
    for element in repeat (each T).self { result += " \(element)" }
    return result
  }
}

@inline(never)
func noescape<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> String {
  callWithTypes(9, (First, repeat each Rest).self)
}

// CHECK-NEXT: 9 Int String Double
print(noescape(1, "a", 2.0))

// The box of a fixed-size noncopyable value stores its generic arguments too.

struct Resource<each T>: ~Copyable {
  let id: Int
  borrowing func describe() -> String {
    var result = "\(id)"
    for element in repeat (each T).self { result += " \(element)" }
    return result
  }
  deinit { print("deinit", describe()) }
}

@_transparent
func makeBox<each T>(_ type: (repeat each T).Type) -> () -> String {
  var resource = Resource<repeat each T>(id: 10)
  return {
    let result = resource.describe()
    resource = Resource<repeat each T>(id: 11)
    return result
  }
}

@inline(never)
func box<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> () -> String {
  makeBox((First, repeat each Rest).self)
}

// CHECK-NEXT: deinit 10 Int String Double
// CHECK-NEXT: 10 Int String Double
// CHECK-NEXT: deinit 11 Int String Double
do {
  let fn = box(1, "a", 2.0)
  print(fn())
}

@_transparent
func makeMixedBox<Element, First, each Rest>(
  _ element: Element, _ first: First, _ rest: (repeat each Rest).Type
) -> () -> String {
  makeBox((First, Element, repeat each Rest).self)
}

@inline(never)
func elementBoxes<First, each Rest>(
  _ first: First, _ rest: repeat each Rest
) -> [() -> String] {
  var result: [() -> String] = []
  for value in repeat each rest {
    result.append(makeMixedBox(value, first, (repeat each Rest).self))
  }
  return result
}

// CHECK-NEXT: deinit 10 Int String String Double
// CHECK-NEXT: 10 Int String String Double
// CHECK-NEXT: deinit 10 Int Double String Double
// CHECK-NEXT: 10 Int Double String Double
// CHECK-NEXT: deinit 11 Int String String Double
// CHECK-NEXT: deinit 11 Int Double String Double
do {
  let fns = elementBoxes(1, "a", 2.0)
  for fn in fns { print(fn()) }
}
// CHECK-NEXT: done
print("done")
