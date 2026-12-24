mod test_pta;

pub global MAX_N: u32 = 100;
pub global R0: Field = 500;
pub global COORD_OFFSET: i64 = 100_000_000;
pub global MAX_S_GAP: u32 = 15;
pub global MAX_D_GAP: u32 = 160;
pub global MAX_PRIME_BOUND: Field = 2_000_000;

unconstrained fn div_mod_hint(val: Field, modulus: Field) -> (Field, Field) {
    let v = val as u64;
    let m = modulus as u64;
    ((v / m) as Field, (v % m) as Field)
}

unconstrained fn factor_pd_minus_1(pd: Field) -> ([bool; 21], u32) {
    let mut d_odd: u64 = (pd as u64) - 1;
    let mut r: u32 = 0;
    for _ in 0..21 {
        if (d_odd % 2) == 0 {
            d_odd = d_odd / 2;
            r += 1;
        }
    }
    let mut bits: [bool; 21] = [false; 21];
    let mut tmp = d_odd;
    for k in 0..21 {
        bits[k] = (tmp % 2) == 1;
        tmp = tmp / 2;
    }
    (bits, r)
}

// Sound exact modular multiplication for 0 <= a, b < m <= 2,000,000 < 2^21.
// Since a*b < 2^42 and q*m + r < 2^43 << p_BN254, equality lifts exactly to Z.
fn mul_mod_21(a: Field, b: Field, m: Field) -> Field {
    let prod = a * b;
    let (q, r) = unsafe { div_mod_hint(prod, m) };
    q.assert_max_bit_size::<21>();
    r.assert_max_bit_size::<21>();
    (m - 1 - r).assert_max_bit_size::<21>();
    assert(prod == q * m + r);
    r
}

fn mod_pow_bits(base: Field, exp_bits: [bool; 21], m: Field) -> Field {
    let mut result: Field = 1;
    let mut cur: Field = base;
    for k in 0..21 {
        let next_res = mul_mod_21(result, cur, m);
        result = if exp_bits[k] { next_res } else { result };
        cur = mul_mod_21(cur, cur, m);
    }
    result
}

// 100% deterministic primality for 2 <= ps <= 257 (< 17^2 = 289) via small primes {2,3,5,7,11,13}.
fn assert_prime_small(ps: Field) {
    (ps - 2).assert_max_bit_size::<8>();
    let small_primes: [Field; 6] = [2, 3, 5, 7, 11, 13];
    for idx in 0..6 {
        let q = small_primes[idx];
        let (quot, rem) = unsafe { div_mod_hint(ps, q) };
        quot.assert_max_bit_size::<8>();
        rem.assert_max_bit_size::<4>();
        (q - 1 - rem).assert_max_bit_size::<4>();
        assert(quot * q + rem == ps);
        assert((ps == q) | (rem != 0));
    }
}

// 100% deterministic Miller-Rabin for 62 <= pd <= 2,000,000 using bases {2, 7, 61} (Jaeschke 1993).
fn assert_prime_miller_rabin(pd: Field) {
    (pd - 62).assert_max_bit_size::<21>();
    (MAX_PRIME_BOUND - pd).assert_max_bit_size::<21>();

    let (d_odd_bits, r_pow) = unsafe { factor_pd_minus_1(pd) };
    assert(r_pow >= 1);
    assert(r_pow <= 20);
    assert(d_odd_bits[0]);

    let mut d_odd: Field = 0;
    let mut pow2_k: Field = 1;
    let mut pow2_r: Field = 0;
    for k in 0..21 {
        if d_odd_bits[k] {
            d_odd += pow2_k;
        }
        if (k as u32) == r_pow {
            pow2_r = pow2_k;
        }
        pow2_k = pow2_k * 2;
    }
    assert(d_odd * pow2_r == pd - 1);

    let bases: [Field; 3] = [2, 7, 61];
    for b_idx in 0..3 {
        let a = bases[b_idx];
        let mut x = mod_pow_bits(a, d_odd_bits, pd);
        let mut passed = (x == 1) | (x == pd - 1);
        for step in 1..21 {
            x = mul_mod_21(x, x, pd);
            if ((step as u32) < r_pow) & (x == pd - 1) {
                passed = true;
            }
        }
        assert(passed);
    }
}

pub fn compute_word_commitment(n: u32, types: [Field; 100], word_salt: Field) -> Field {
    let mut preimage: [Field; 102] = [0; 102];
    preimage[0] = n as Field;
    preimage[1] = word_salt;
    for i in 0..100 {
        preimage[i + 2] = types[i];
    }
    std::hash::pedersen_hash(preimage)
}

pub fn compute_inv_commitment(ps: Field, pd: Field, inv_salt: Field) -> Field {
    std::hash::pedersen_hash([ps, pd, ps * pd, inv_salt])
}

pub fn pta_circuit(
    word_commit: Field,
    inv_commit: Field,
    // Shifted integer coordinates: centers_shifted[i][c] = center[i][c] + 10^8 in [0, 2^28 - 1]
    centers_shifted: [[Field; 3]; 100],
    // Unit axis vectors with entries in {-1, 0, 1} represented in Field
    orientations: [[Field; 3]; 100],
    // Torus types in {0, 1, 2, 3, 4} => R_t = 2500 + 1000*t > 4*R0 = 2000
    types: [Field; 100],
    is_active: [bool; 100],
    n: u32,
    ps: Field,
    pd: Field,
    s_gap_a: [Field; 15],
    s_gap_b: [Field; 15],
    d_gap_a: [Field; 160],
    d_gap_b: [Field; 160],
    word_salt: Field,
    inv_salt: Field
) {
    // 1. Active flag contiguity, canonical inactive padding, and deterministic radii
    assert(n >= 3);
    assert(n <= MAX_N);

    let mut act_f: [Field; 100] = [0; 100];
    let mut radii: [Field; 100] = [0; 100];
    let mut count: Field = 0;

    for i in 0..100 {
        let af: Field = is_active[i] as Field;
        act_f[i] = af;
        count += af;

        let t = types[i];
        // Enforce t in {0, 1, 2, 3, 4} and canonical t == 0 when inactive
        assert(t * (t - 1) * (t - 2) * (t - 3) * (t - 4) == 0);
        assert((1 - af) * t == 0);

        // Deterministic linear radius formula R_t = 2500 + 1000*t
        radii[i] = af * (2500 + 1000 * t);

        if i < 99 {
            let next_af: Field = is_active[i + 1] as Field;
            assert(next_af * (1 - af) == 0);
        }
    }
    assert(count == n as Field);

    // 2. Coordinate range bounds (< 2^28) and axis-aligned unit orientations
    for i in 0..100 {
        centers_shifted[i][0].assert_max_bit_size::<28>();
        centers_shifted[i][1].assert_max_bit_size::<28>();
        centers_shifted[i][2].assert_max_bit_size::<28>();

        let ox = orientations[i][0];
        let oy = orientations[i][1];
        let oz = orientations[i][2];
        assert(ox * (ox - 1) * (ox + 1) == 0);
        assert(oy * (oy - 1) * (oy + 1) == 0);
        assert(oz * (oz - 1) * (oz + 1) == 0);
        assert(act_f[i] * (ox * ox + oy * oy + oz * oz - 1) == 0);
    }

    // 3. Hardened 3D Hopf linking (PTA-2) + exact diameter accumulation
    //    L_{j,j+1} = R_j + R_{j+1} - 3*R0 = R_j + R_{j+1} - 1500
    //    Enforces BOTH (p_{j+1}-p_j).d_j == 0 AND (p_{j+1}-p_j).d_{j+1} == 0.
    let mut d_computed: Field = 0;
    for j in 0..99 {
        let pair_act = act_f[j] * act_f[j + 1];
        let dx = centers_shifted[j + 1][0] - centers_shifted[j][0];
        let dy = centers_shifted[j + 1][1] - centers_shifted[j][1];
        let dz = centers_shifted[j + 1][2] - centers_shifted[j][2];
        let dist_sq = dx * dx + dy * dy + dz * dz;

        let link_dist = radii[j] + radii[j + 1] - 3 * R0;
        assert(pair_act * (dist_sq - link_dist * link_dist) == 0);

        let dot_axes = orientations[j][0] * orientations[j + 1][0]
            + orientations[j][1] * orientations[j + 1][1]
            + orientations[j][2] * orientations[j + 1][2];
        let dot_first = dx * orientations[j][0] + dy * orientations[j][1] + dz * orientations[j][2];
        let dot_second = dx * orientations[j + 1][0] + dy * orientations[j + 1][1] + dz * orientations[j + 1][2];

        assert(pair_act * dot_axes == 0);
        assert(pair_act * dot_first == 0);
        assert(pair_act * dot_second == 0);

        d_computed += pair_act * link_dist;
    }

    // 4. Disjointness of all 4,851 non-consecutive pairs (PTA-3) in pure Field
    //    Since centers_shifted in [0, 2^28-1], dij_sq < 3*2^56 < 2^58 and bound^2 < 2^28.
    //    In BN254, (dij_sq - bound^2) < 2^60 holds iff dij_sq >= bound^2 in Z.
    for i in 0..100 {
        for j in 0..100 {
            if j > i + 1 {
                let pair_act = act_f[i] * act_f[j];
                let dx = centers_shifted[j][0] - centers_shifted[i][0];
                let dy = centers_shifted[j][1] - centers_shifted[i][1];
                let dz = centers_shifted[j][2] - centers_shifted[i][2];
                let dij_sq = dx * dx + dy * dy + dz * dz;

                let bound = radii[i] + radii[j] + 2 * R0;
                let diff = pair_act * (dij_sq - bound * bound);
                diff.assert_max_bit_size::<60>();
            }
        }
    }

    // 5. Exact deterministic primality + division-free composite gap witnesses
    let s: Field = 2 * ((n as Field) - 1);
    let s_gap = s - ps;
    s_gap.assert_max_bit_size::<4>(); // 0 <= s - ps <= 15
    assert_prime_small(ps);

    let s_gap_u32 = s_gap as u32;
    for k in 0..15 {
        let in_gap: Field = ((k as u32) < s_gap_u32) as Field;
        let cand = ps + (k as Field) + 1;
        let a = s_gap_a[k];
        let b = s_gap_b[k];
        a.assert_max_bit_size::<8>();
        b.assert_max_bit_size::<8>();
        (in_gap * (a - 2)).assert_max_bit_size::<8>();
        (in_gap * (b - 2)).assert_max_bit_size::<8>();
        assert(in_gap * (a * b - cand) == 0);
    }

    let d_gap = pd - d_computed;
    d_gap.assert_max_bit_size::<8>();
    ((MAX_D_GAP as Field) - d_gap).assert_max_bit_size::<8>(); // 0 <= pd - d <= 160
    assert_prime_miller_rabin(pd);

    let d_gap_u32 = d_gap as u32;
    for k in 0..160 {
        let in_gap: Field = ((k as u32) < d_gap_u32) as Field;
        let cand = d_computed + (k as Field);
        let a = d_gap_a[k];
        let b = d_gap_b[k];
        a.assert_max_bit_size::<21>();
        b.assert_max_bit_size::<21>();
        (in_gap * (a - 2)).assert_max_bit_size::<21>();
        (in_gap * (b - 2)).assert_max_bit_size::<21>();
        assert(in_gap * (a * b - cand) == 0);
    }

    // 6. Salted Pedersen commitments for full Zero-Knowledge
    assert(word_commit == compute_word_commitment(n, types, word_salt));
    assert(inv_commit == compute_inv_commitment(ps, pd, inv_salt));
}

fn main(
    word_commit: pub Field,
    inv_commit: pub Field,
    centers_shifted: [[Field; 3]; 100],
    orientations: [[Field; 3]; 100],
    types: [Field; 100],
    is_active: [bool; 100],
    n: u32,
    ps: Field,
    pd: Field,
    s_gap_a: [Field; 15],
    s_gap_b: [Field; 15],
    d_gap_a: [Field; 160],
    d_gap_b: [Field; 160],
    word_salt: Field,
    inv_salt: Field
) {
    pta_circuit(
        word_commit,
        inv_commit,
        centers_shifted,
        orientations,
        types,
        is_active,
        n,
        ps,
        pd,
        s_gap_a,
        s_gap_b,
        d_gap_a,
        d_gap_b,
        word_salt,
        inv_salt
    );
}