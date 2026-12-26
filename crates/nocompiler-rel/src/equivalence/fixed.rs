//! Shared AArch64 semantics for fixed observations. The caller supplies
//! Lean names for decoded code, domain and entry and binds the resulting
//! statement to the input format. No file or placement policy lives here.
pub(crate) struct FixedProof {
    pub declarations: String,
    pub claim: String,
    pub term: String,
}

// Lean's diagnostic can fail to reduce the check. Report a mismatch only
// after the kernel confirms that the same check returned false.
pub(crate) fn check_true(kernel: bool, rejection: &str) -> String {
    if !kernel {
        return "by native_decide".into();
    }
    format!(
        r#"by first | decide +kernel | (refine Eq.trans (b := false) ?_ ?_; decide +kernel; fail "{rejection}")"#
    )
}

pub(crate) fn prove(
    sides: &str,
    certificate: &str,
    hand: bool,
    refinement: bool,
    kernel: bool,
) -> FixedProof {
    let (check, arg, sound) = if hand {
        (
            "checkFixedH",
            " hand",
            "checkFixedH_sound full_observations_ok hand_ok",
        )
    } else {
        ("checkFixed", "", "checkFixed_sound full_observations_ok")
    };
    let ns = "NoCompiler.ISA.AArch64.Rel.ExactVec";
    let proof = check_true(kernel, "fixed observation check returned false");
    let declarations = format!(
        "theorem full_observations_ok :\n    {ns}.{check} {sides} {certificate}{arg} = true := {proof}\n"
    );
    let (relation, term) = if refinement {
        (
            "FixedRefinement",
            format!("{ns}.refineFixed ({ns}.{sound}) (by verify_leaf) (by verify_leaf)"),
        )
    } else {
        ("FixedEquivalence", format!("{ns}.{sound}"))
    };
    FixedProof {
        declarations,
        claim: format!("{ns}.{relation} {sides}"),
        term,
    }
}
