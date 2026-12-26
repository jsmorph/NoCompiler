import NoCompiler
import NoCompiler.Tactic.NativeGuard

/-!
The native guard checks each entry point the tools evaluate with `native_decide`.
-/

open NoCompiler.Tactic

-- RV64 typed: function and program checks
#nocompiler_native_guard NoCompiler.ISA.RV64.Typed.Fn.check NoCompiler.ISA.RV64.Typed.Fn.instr
  NoCompiler.ISA.RV64.Typed.Prog.check
-- AArch64 typed
#nocompiler_native_guard NoCompiler.ISA.AArch64.Typed.Fn.check NoCompiler.ISA.AArch64.Typed.Fn.instr NoCompiler.ISA.AArch64.Typed.Prog.check
-- ARMv7E-M (Thumb-2) typed
#nocompiler_native_guard NoCompiler.ISA.Armv7EM.Typed.Fn.check NoCompiler.ISA.Armv7EM.Typed.Fn.instrOk
  NoCompiler.ISA.Armv7EM.Typed.Prog.check
-- RV64 relational: path checkers with refutation tables, the split checker, the DAG checkers
#nocompiler_native_guard NoCompiler.ISA.RV64.Rel.check NoCompiler.ISA.RV64.Rel.checkV NoCompiler.ISA.RV64.Rel.checkVH
  NoCompiler.ISA.RV64.Rel.checkH NoCompiler.Rel.refCheck NoCompiler.Rel.Gen.checkWithZoneChecks
  NoCompiler.ISA.RV64.Rel.Dag.dagCheck NoCompiler.ISA.RV64.Rel.DagN.dagCheckN
  NoCompiler.ISA.RV64.Rel.DagSig.sigRegionsOk NoCompiler.ISA.RV64.Rel.DagSig.sigInputOk
-- AArch64 / ARMv7E-M relational
#nocompiler_native_guard NoCompiler.ISA.AArch64.Rel.check NoCompiler.ISA.AArch64.Rel.checkV
  NoCompiler.ISA.AArch64.Rel.checkVH NoCompiler.ISA.AArch64.Rel.Dag.dagCheckA
#nocompiler_native_guard NoCompiler.ISA.Armv7EM.Rel.check NoCompiler.ISA.Armv7EM.Rel.checkV
  NoCompiler.ISA.Armv7EM.Rel.checkVH
-- deployment: the ELF parse and binding checks of `equiv prove --scope deployment`
#nocompiler_native_guard NoCompiler.Deployment.ELF.Image.parse NoCompiler.Deployment.Binding.rvBind
  NoCompiler.Deployment.Binding.thumbBind NoCompiler.Deployment.ELF.parseElfWith
  NoCompiler.Deployment.Binding.linuxCheck NoCompiler.Deployment.ELF.Elf.sameOutside
-- L4 / multi-region generated region checks (RV64 and AArch64)
#nocompiler_native_guard NoCompiler.Rel.refuteQuery NoCompiler.Rel.sigEntails
  NoCompiler.ISA.RV64.Rel.sigPreOk2 NoCompiler.ISA.RV64.Rel.sigWeaker
  NoCompiler.ISA.RV64.Rel.Replacement.Context.outsAll NoCompiler.ISA.RV64.Rel.Replacement.Context.regionDL
  NoCompiler.ISA.RV64.Rel.Replacement.Context.regionDR NoCompiler.Deployment.Replacement.InPlace.RV64.noFpR
  NoCompiler.Deployment.Analysis.ControlFlow.RV64.freePre NoCompiler.Deployment.Replacement.InPlace.RV64.segCovers
  NoCompiler.ISA.AArch64.Rel.checkUV NoCompiler.ISA.AArch64.Rel.typedLeafOk NoCompiler.ISA.AArch64.Rel.uniOkWith
  NoCompiler.ISA.AArch64.Rel.sigEntails NoCompiler.ISA.AArch64.Rel.sigPreOk2 NoCompiler.ISA.AArch64.Rel.sigWeaker
  NoCompiler.Deployment.Analysis.Scan.AArch64.outsAll NoCompiler.Deployment.Analysis.Scan.AArch64.regionDL
  NoCompiler.Deployment.Analysis.Scan.AArch64.regionDR NoCompiler.Deployment.Analysis.Scan.AArch64.noFpR
  NoCompiler.Deployment.Analysis.Scan.AArch64.noFlagsAuxCode

-- the guard itself: an `@[implemented_by]` checker is refused
/-- error: native guard failed:
  NoCompiler.Rel.refutesSMT: @[implemented_by NoCompiler.Rel.refutesSMTImpl] -/
#guard_msgs in #nocompiler_native_guard NoCompiler.Rel.refutesSMT

-- The two references to `decInfer` must yield one finding for `refutesSMT`.
/-- error: native guard failed:
  NoCompiler.Rel.refutesSMT: @[implemented_by NoCompiler.Rel.refutesSMTImpl] -/
#guard_msgs in #nocompiler_native_guard NoCompiler.Rel.decInfer NoCompiler.Rel.decInfer

namespace GuardTest

inductive Spine (α : Type u) : Nat → Type u where
  | nil : Spine α 0
  | cons (x : α) (xs : Spine α n) : Spine α (n + 1)

#nocompiler_native_guard Spine.ctorIdx

set_option genCtorIdx false in
inductive BadCases where | left | right

unsafe def BadCases.ctorIdx._impl (x : BadCases) : Nat := getObjTagNat x
@[implemented_by BadCases.ctorIdx._impl]
def BadCases.ctorIdx (x : BadCases) : Nat :=
  BadCases.casesOn (motive := fun x => Nat) x (nat_lit 1) (nat_lit 0)

/-- error: native guard failed:
  GuardTest.BadCases.ctorIdx: @[implemented_by GuardTest.BadCases.ctorIdx._impl] -/
#guard_msgs in #nocompiler_native_guard BadCases.ctorIdx

set_option genCtorIdx false in
inductive BadTag where | left | right

unsafe def BadTag.ctorIdx._impl (x : BadTag) : Nat := getObjTagNat x + 1
@[implemented_by BadTag.ctorIdx._impl]
def BadTag.ctorIdx (x : BadTag) : Nat :=
  BadTag.casesOn (motive := fun x => Nat) x (nat_lit 0) (nat_lit 1)

/-- error: native guard failed:
  GuardTest.BadTag.ctorIdx: @[implemented_by GuardTest.BadTag.ctorIdx._impl] -/
#guard_msgs in #nocompiler_native_guard BadTag.ctorIdx

end GuardTest
