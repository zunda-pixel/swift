//===--- NecessaryBindings.h - Optimizing archetype bindings ----*- C++ -*-===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2017 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//
//
// This file defines a utility class for saving and restoring the
// archetype metadata necessary in order to carry out value operations
// on a type.
//
// This is a supplemental API of GenProto.
//
//===----------------------------------------------------------------------===//

#ifndef SWIFT_IRGEN_NECESSARYBINDINGS_H
#define SWIFT_IRGEN_NECESSARYBINDINGS_H

#include "GenericRequirement.h"
#include "llvm/ADT/SetVector.h"
#include "swift/AST/Types.h"

namespace swift {
  class CanType;
  enum class MetadataState : size_t;
  class ProtocolDecl;
  class ProtocolConformanceRef;
  class SpecializedProtocolConformance;

  namespace irgen {
  class Address;
  class Explosion;
  class IRGenFunction;
  class IRGenModule;
  class Size;

/// NecessaryBindings - The set of metadata that must be saved in
/// order to perform some set of operations on a type.
class NecessaryBindings {
  llvm::SetVector<GenericRequirement> RequirementsSet;
  SubstitutionMap SubMap;
  bool NoEscape;

  /// The requirements of a generic environment of the caller.
  struct EnvironmentBindings {
    /// The forwarding substitutions of the environment.
    SubstitutionMap SubMap;
    SmallVector<GenericRequirement, 4> Requirements;
  };

  /// If a pack parameter is substituted with anything other than a forwarded
  /// pack parameter of the caller, e.g. `Pack{First, repeat each Rest}`, the
  /// pack alone isn't enough to recover the metadata of its components, which
  /// is needed to handle a captured `(repeat each T)`. The bindings then also
  /// include everything that is required by the generic environments that the
  /// components come from. These are stored after \c RequirementsSet.
  SmallVector<EnvironmentBindings, 1> Environments;

public:
  NecessaryBindings() {}
  NecessaryBindings(SubstitutionMap subs, bool noEscape)
    : SubMap(subs), NoEscape(noEscape) {}
  
  SubstitutionMap getSubstitutionMap() const {
    return SubMap;
  }

  /// Collect the necessary bindings to invoke a function with the given
  /// signature.
  static NecessaryBindings forPartialApplyForwarder(IRGenModule &IGM,
                                                    CanSILFunctionType origType,
                                                    SubstitutionMap subs,
                                                    bool noEscape,
                                                    bool considerParameterSources);

  /// Collect the necessary bindings to be able to destroy a value inside of a
  /// fixed-layout boxed allocation.
  static NecessaryBindings forFixedBox(IRGenModule &IGM,
                                       SILBoxType *box);

  void addRequirement(GenericRequirement requirement) {
    auto type = requirement.getTypeParameter().subst(SubMap);
    // Only an archetype or a dynamic Self type (which is local to the caller
    // like an archetype's) needs to be bound.
    if (!type->hasArchetype() && !type->hasDynamicSelfType())
      return;

    // The shape of a pack without expansions is a constant.
    if (requirement.isShape() && !type->getReducedShape()->hasArchetype())
      return;

    RequirementsSet.insert(requirement);
  }

  /// Call \p fn for each of the bindings, in the order in which they are
  /// stored, with the substitutions that apply to the requirement.
  void forEach(llvm::function_ref<void(GenericRequirement, SubstitutionMap)> fn)
      const {
    for (auto requirement : RequirementsSet)
      fn(requirement, SubMap);
    for (auto &env : Environments)
      for (auto requirement : env.Requirements)
        fn(requirement, env.SubMap);
  }

  size_t size() const {
    size_t result = RequirementsSet.size();
    for (auto &env : Environments)
      result += env.Requirements.size();
    return result;
  }

  /// Is the work to do trivial?
  bool empty() const { return size() == 0; }

  /// Returns the required size of the bindings.
  /// Pointer alignment is sufficient.
  Size getBufferSize(IRGenModule &IGM) const;

  /// Save the necessary bindings to the given buffer.
  ///
  /// If `replacementSubs` has a value, then the bindings saved are taken from
  /// the given substitution map instead of the substitutions
  void save(IRGenFunction &IGF, Address buffer,
            std::optional<SubstitutionMap> replacementSubs = std::nullopt)
            const;

  /// Restore the necessary bindings from the given buffer.
  void restore(IRGenFunction &IGF, Address buffer, MetadataState state) const;

private:
  void computeBindings(IRGenModule &IGM,
                       CanSILFunctionType origType,
                       bool considerParameterSources);

  /// Find the generic environments whose requirements have to be bound when
  /// \c RequirementsSet is substituted with \p subs, and add them to \p result.
  void collectEnvironments(SubstitutionMap subs,
                           SmallVectorImpl<GenericEnvironment *> &result) const;

  /// Get the address of the bindings starting at index \p i.
  static Address projectBindings(IRGenFunction &IGF, Address buffer, size_t i);
};

} // end namespace irgen
} // end namespace swift

#endif
