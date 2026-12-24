use crate::{compute_inv_commitment, compute_word_commitment, pta_circuit};

unconstrained fn is_prime_u64(x: u64) -> bool {
    let mut res = true;
    if x < 2 {
        res = false;
    } else if x == 2 {
        res = true;
    } else if (x % 2) == 0 {
        res = false;
    } else {
        let mut f: u64 = 3;
        for _ in 0..2000 {
            if f * f <= x {
                if (x % f) == 0 {
                    res = false;
                }
                f += 2;
            }
        }
    }
    res
}

unconstrained fn factor_pair(x: u64) -> (Field, Field) {
    let mut a: u64 = 0;
    if (x % 2) == 0 {
        a = 2;
    } else {
        let mut f: u64 = 3;
        for _ in 0..2000 {
            if (a == 0) & (f * f <= x) {
                if (x % f) == 0 {
                    a = f;
                }
                f += 2;
            }
        }
    }
    if a == 0 { a = 1; }
    (a as Field, (x / a) as Field)
}

unconstrained fn build_linear_witness(
    n: u32,
    word_types: [Field; 100],
    word_salt: Field,
    inv_salt: Field
) -> (
    Field, Field, [[Field; 3]; 100], [[Field; 3]; 100], [Field; 100], [bool; 100],
    Field, Field, [Field; 15], [Field; 15], [Field; 160], [Field; 160]
) {
    let offset: u64 = 100_000_000;
    let mut centers: [[Field; 3]; 100] = [[offset as Field; 3]; 100];
    let mut orientations: [[Field; 3]; 100] = [[0; 3]; 100];
    let mut is_active: [bool; 100] = [false; 100];
    let mut types: [Field; 100] = [0; 100];

    let mut cur_x: u64 = offset;
    let mut d: u64 = 0;

    for i in 0..100 {
        if i < n {
            is_active[i] = true;
            types[i] = word_types[i];
            if (i % 2) == 0 {
                orientations[i] = [0, 0, 1];
            } else {
                orientations[i] = [0, 1, 0];
            }
            if i > 0 {
                let r_prev = 2500 + 1000 * (types[i - 1] as u64);
                let r_cur = 2500 + 1000 * (types[i] as u64);
                let step = r_prev + r_cur - 1500;
                cur_x += step;
                d += step;
            }
            centers[i] = [cur_x as Field, offset as Field, offset as Field];
        }
    }

    let s: u64 = 2 * ((n as u64) - 1);
    let mut ps_u64: u64 = s;
    for _ in 0..15 {
        if !is_prime_u64(ps_u64) {
            ps_u64 -= 1;
        }
    }
    let mut s_gap_a: [Field; 15] = [0; 15];
    let mut s_gap_b: [Field; 15] = [0; 15];
    for k in 0..15 {
        let cand = ps_u64 + (k as u64) + 1;
        if cand <= s {
            let (a, b) = factor_pair(cand);
            s_gap_a[k] = a;
            s_gap_b[k] = b;
        }
    }

    let mut pd_u64: u64 = d;
    for _ in 0..160 {
        if !is_prime_u64(pd_u64) {
            pd_u64 += 1;
        }
    }
    let mut d_gap_a: [Field; 160] = [0; 160];
    let mut d_gap_b: [Field; 160] = [0; 160];
    for k in 0..160 {
        let cand = d + (k as u64);
        if cand < pd_u64 {
            let (a, b) = factor_pair(cand);
            d_gap_a[k] = a;
            d_gap_b[k] = b;
        }
    }

    let ps = ps_u64 as Field;
    let pd = pd_u64 as Field;
    let wc = compute_word_commitment(n, types, word_salt);
    let ic = compute_inv_commitment(ps, pd, inv_salt);
    (wc, ic, centers, orientations, types, is_active, ps, pd, s_gap_a, s_gap_b, d_gap_a, d_gap_b)
}

#[test]
fn test_valid_n3_above_old_7919_cap() {
    let mut word: [Field; 100] = [0; 100];
    word[0] = 0;
    word[1] = 1;
    word[2] = 0;
    let (wc, ic, c, o, t, act, ps, pd, sa, sb, da, db) = unsafe {
        build_linear_witness(3, word, 12345, 67890)
    };
    assert(ps == 3);
    assert(pd == 9001);
    pta_circuit(wc, ic, c, o, t, act, 3, ps, pd, sa, sb, da, db, 12345, 67890);
}

#[test]
fn test_valid_n15_breaks_old_n10_barrier() {
    let mut word: [Field; 100] = [0; 100];
    let pat: [Field; 15] = [0, 1, 2, 3, 4, 4, 3, 2, 1, 0, 2, 4, 1, 3, 0];
    for i in 0..15 {
        word[i] = pat[i];
    }
    let (wc, ic, c, o, t, act, ps, pd, sa, sb, da, db) = unsafe {
        build_linear_witness(15, word, 111, 222)
    };
    pta_circuit(wc, ic, c, o, t, act, 15, ps, pd, sa, sb, da, db, 111, 222);
}

#[test(should_fail)]
fn test_reject_noncontiguous_active_attack() {
    let word: [Field; 100] = [0; 100];
    let (wc, ic, c, o, t, mut act, ps, pd, sa, sb, da, db) = unsafe {
        build_linear_witness(3, word, 11, 22)
    };
    act[1] = false;
    act[3] = true;
    pta_circuit(wc, ic, c, o, t, act, 3, ps, pd, sa, sb, da, db, 11, 22);
}

#[test(should_fail)]
fn test_reject_unlinked_tori_attack() {
    let mut word: [Field; 100] = [0; 100];
    word[1] = 1;
    let (wc, ic, mut c, o, t, act, ps, pd, sa, sb, da, db) = unsafe {
        build_linear_witness(3, word, 33, 44)
    };
    let off: Field = 100_000_000;
    c[1] = [off, off, off + 4500];
    c[2] = [off, off, off + 9000];
    pta_circuit(wc, ic, c, o, t, act, 3, ps, pd, sa, sb, da, db, 33, 44);
}