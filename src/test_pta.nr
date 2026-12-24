use crate::{
    ALLOWED_RADII, R0, compute_inv_commitment, compute_word_commitment,
    is_prime_deterministic, pta_circuit
};

fn smallest_divisor(x: u64) -> u64 {
    let mut div: u64 = 0;
    if (x % 2) == 0 {
        div = 2;
    } else {
        let mut f: u64 = 3;
        for _ in 0..2000 {
            if (div == 0) & (f * f <= x) {
                if (x % f) == 0 {
                    div = f;
                }
                f += 2;
            }
        }
    }
    div
}

fn build_valid_linear_witness(
    n: u32,
    word_types: [u32; 100],
    word_salt: Field,
    inv_salt: Field
) -> (
    Field, Field, [[i64; 3]; 100], [[i8; 3]; 100], [u32; 100], [bool; 100],
    u64, u64, [u64; 16], [u64; 160]
) {
    let mut centers: [[i64; 3]; 100] = [[0; 3]; 100];
    let mut orientations: [[i8; 3]; 100] = [[0; 3]; 100];
    let mut is_active: [bool; 100] = [false; 100];
    let mut types: [u32; 100] = [0; 100];

    let mut cur_x: i64 = 0;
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
                let r_prev = ALLOWED_RADII[types[i - 1]];
                let r_cur = ALLOWED_RADII[types[i]];
                let step = r_prev + r_cur - 3 * R0;
                cur_x += step as i64;
                d += step;
            }
            centers[i] = [cur_x, 0, 0];
        }
    }

    let s: u64 = 2 * ((n as u64) - 1);
    let mut ps: u64 = s;
    for _ in 0..16 {
        if !is_prime_deterministic(ps) {
            ps -= 1;
        }
    }
    let mut s_gap_factors: [u64; 16] = [0; 16];
    for k in 0..16 {
        let cand = ps + (k as u64) + 1;
        if cand <= s {
            s_gap_factors[k] = smallest_divisor(cand);
        }
    }

    let mut pd: u64 = d;
    for _ in 0..160 {
        if !is_prime_deterministic(pd) {
            pd += 1;
        }
    }
    let mut d_gap_factors: [u64; 160] = [0; 160];
    for k in 0..160 {
        let cand = d + (k as u64);
        if cand < pd {
            d_gap_factors[k] = smallest_divisor(cand);
        }
    }

    let word_commit = compute_word_commitment(n, types, word_salt);
    let inv_commit = compute_inv_commitment(ps, pd, inv_salt);

    (word_commit, inv_commit, centers, orientations, types, is_active, ps, pd, s_gap_factors, d_gap_factors)
}

#[test]
fn test_valid_n3_above_old_7919_cap() {
    let mut word = [0u32; 100];
    word[0] = 0; // R = 2500
    word[1] = 1; // R = 3500
    word[2] = 0; // R = 2500  => d = 9000, pd = 9001 (> 7919!)
    let (wc, ic, c, o, t, act, ps, pd, sf, df) = build_valid_linear_witness(3, word, 12345, 67890);
    assert(ps == 3);
    assert(pd == 9001);
    pta_circuit(wc, ic, c, o, t, act, 3, ps, pd, sf, df, 12345, 67890);
}

#[test]
fn test_valid_n15_breaks_old_n10_barrier() {
    let mut word = [0u32; 100];
    let pattern: [u32; 15] = [0, 1, 2, 3, 4, 4, 3, 2, 1, 0, 2, 4, 1, 3, 0];
    for i in 0..15 {
        word[i] = pattern[i];
    }
    let (wc, ic, c, o, t, act, ps, pd, sf, df) = build_valid_linear_witness(15, word, 111, 222);
    pta_circuit(wc, ic, c, o, t, act, 15, ps, pd, sf, df, 111, 222);
}

#[test(should_fail)]
fn test_reject_noncontiguous_active_attack() {
    let mut word = [0u32; 100];
    let (wc, ic, c, o, t, mut act, ps, pd, sf, df) = build_valid_linear_witness(3, word, 11, 22);
    act[1] = false;
    act[3] = true;
    pta_circuit(wc, ic, c, o, t, act, 3, ps, pd, sf, df, 11, 22);
}

#[test(should_fail)]
fn test_reject_unlinked_tori_attack() {
    let mut word = [0u32; 100];
    word[0] = 0;
    word[1] = 1;
    word[2] = 0;
    let (wc, ic, mut c, o, t, act, ps, pd, sf, df) = build_valid_linear_witness(3, word, 33, 44);
    c[1] = [0, 0, 4500];
    c[2] = [0, 0, 9000];
    pta_circuit(wc, ic, c, o, t, act, 3, ps, pd, sf, df, 33, 44);
}

#[test(should_fail)]
fn test_reject_composite_prime_forgery() {
    let mut word = [0u32; 100];
    word[0] = 0;
    word[1] = 1;
    word[2] = 0;
    let (wc, _, c, o, t, act, ps, _, sf, mut df) = build_valid_linear_witness(3, word, 55, 66);
    let fake_pd: u64 = 9003;
    df[0] = 2;
    df[1] = 1;
    df[2] = 2;
    let fake_ic = compute_inv_commitment(ps, fake_pd, 66);
    pta_circuit(wc, fake_ic, c, o, t, act, 3, ps, fake_pd, sf, df, 55, 66);
}