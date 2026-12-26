// RUN: %empty-directory(%t)
// RUN: %target-swift-frontend -enable-experimental-feature Embedded -parse-as-library %s -c -o %t/a.o
// RUN: %target-clang -x c -std=c11 -c %S/Inputs/debug-malloc.c -o %t/debug-malloc.o
// RUN: %target-clang %target-clang-resource-dir-opt %t/a.o %t/debug-malloc.o %target-embedded-posix-shim -o %t/a.out
// RUN: %target-run %t/a.out | %FileCheck %s
//
// RUN: %target-swift-frontend -O -enable-experimental-feature Embedded -parse-as-library %s -c -o %t/a_opt.o
// RUN: %target-clang %target-clang-resource-dir-opt %t/a_opt.o %t/debug-malloc.o %target-embedded-posix-shim -o %t/a_opt.out
// RUN: %target-run %t/a_opt.out | %FileCheck %s

// REQUIRES: executable_test
// REQUIRES: swift_in_compiler
// REQUIRES: optimized_stdlib
// REQUIRES: OS=macosx || OS=wasip1
// REQUIRES: swift_feature_Embedded

// The box of an existential whose value does not fit into the inline buffer
// must be deallocated together with the value.

protocol P {
  var id: Int { get set }
}

struct Large: P {
  var id: Int
  var b = 0, c = 0, d = 0
}

final class C {
  deinit { print("deinit") }
}

struct LargeWithClass: P {
  var id = 2
  var b = 0, c = 0
  var object: C
}

@inline(never)
func read(_ value: any P) -> Int { value.id }

@inline(never)
func copyOnWrite() -> Int {
  let original: any P = Large(id: 3)
  var copy = original
  copy.id = 4
  return read(original) + read(copy)
}

@main
struct Main {
  static func main() {
    print("start")
    // CHECK: start

    print(read(Large(id: 1)) == 1)
    // CHECK: malloc({{[0-9]+}})-> [[BOX1:0x[0-9a-f]+]]
    // CHECK: free([[BOX1]])
    // CHECK-NOT: free([[BOX1]])

    print("with class")
    // CHECK: with class
    print(read(LargeWithClass(object: C())) == 2)
    // CHECK: malloc({{[0-9]+}})-> [[M1:0x[0-9a-f]+]]
    // CHECK: malloc({{[0-9]+}})-> [[M2:0x[0-9a-f]+]]
    // CHECK: deinit
    // CHECK-DAG: free([[M1]])
    // CHECK-DAG: free([[M2]])

    print("copy on write")
    // CHECK: copy on write
    print(copyOnWrite() == 7)
    // CHECK: malloc({{[0-9]+}})-> [[ORIGINAL:0x[0-9a-f]+]]
    // CHECK: malloc({{[0-9]+}})-> [[COPY:0x[0-9a-f]+]]
    // CHECK-DAG: free([[ORIGINAL]])
    // CHECK-DAG: free([[COPY]])

    print("done")
    // CHECK: done
  }
}
