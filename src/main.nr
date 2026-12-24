mod test_pta;

pub global MAX_N: u32 = 100;
pub global R0: u64 = 500;
pub global NUM_TYPES: u32 = 5;
// R_min = 2500 > 4 * R0 = 2000 guarantees:
// (1) exact Hopf linking with minimum inter-tube clearance R0, AND
// (2) triangle-inequality satisfiability for arbitrary words of length up to MAX_N = 100.
pub global ALLOWED_RADII: [u64; 5] = [2500, 3500, 4500, 5500, 6500];
pub global MAX_COORD: i64 = 100_000_000;
pub global MAX_S_GAP: u32 = 16;
pub global MAX_D_GAP: u32 = 160;
pub global MAX_PRIME_BOUND: u64 = 2_000_000;

fn mod_pow(mut base: u64, mut exp: u64, modulus: u64) -> u64 {
    let mut result: u64 = 1;
    base = base % modulus;
    for _ in 0..22 {
        if (exp % 2) == 1 {
            result = (result * base) % modulus;
        }
        base = (base * base) % modulus;
        exp = exp / 2;
    }
    result
}

// Deterministic Miller-Rabin for all n < 4,759,123,141 using bases {2, 7, 61}.
// Caller enforces n <= MAX_PRIME_BOUND (2,000,000), so (a * b) never overflows u64.
pub fn is_prime_deterministic(n: u64) -> bool {
    let m_safe: u64 = if n > 1 { n } else { 3 };
    let mut is_p = true;

    if n < 2 {
        is_p = false;
    } else if (n == 2) | (n == 7) | (n == 61) {
        is_p = true;
    } else if (n % 2) == 0 {
        is_p = false;
    } else {
        let mut d_odd: u64 = m_safe - 1;
        let mut r: u32 = 0;
        for _ in 0..22 {
            if (d_odd % 2) == 0 {
                d_odd = d_odd / 2;
                r += 1;
            }
        }
        let bases: [u64; 3] = [2, 7, 61];
        for b_idx in 0..3 {
            let a = bases[b_idx];
            if a < m_safe {
                let mut x = mod_pow(a, d_odd, m_safe);
                let mut passed = (x == 1) | (x == m_safe - 1);
                for step in 1..22 {
                    if step < r {
                        x = (x * x) % m_safe;
                        if x == m_safe - 1 {
                            passed = true;
                        }
                    }
                }
                if !passed {
                    is_p = false;
                }
            }
        }
    }
    is_p
}

pub fn compute_word_commitment(n: u32, types: [u32; 100], word_salt: Field) -> Field {
    let mut preimage: [Field; 102] = [0; 102];
    preimage[0] = n as Field;
    preimage[1] = word_salt;
    for i in 0..100 {
        preimage[i + 2] = types[i] as Field;
    }
    std::hash::pedersen_hash(preimage)
}

pub fn compute_inv_commitment(ps: u64, pd: u64, inv_salt: Field) -> Field {
    let n_prod: u64 = ps * pd;
    std::hash::pedersen_hash([ps as Field, pd as Field, n_prod as Field, inv_salt])
}

pub fn pta_circuit(
    word_commit: Field,
    inv_commit: Field,
    centers: [[i64; 3]; 100],
    orientations: [[i8; 3]; 100],
    types: [u32; 100],
    is_active: [bool; 100],
    n: u32,
    ps: u64,
    pd: u64,
    s_gap_factors: [u64; 16],
    d_gap_factors: [u64; 160],
    word_salt: Field,
    inv_salt: Field
) {
    // 1. Active flag contiguity, bounds, and canonical inactive padding
    assert(n >= 3);
    assert(n <= MAX_N);
    let mut count: u32 = 0;
    for i in 0..100 {
        if is_active[i] {
            count += 1;
            assert(types[i] < NUM_TYPES);
        } else {
            assert(types[i] == 0);
        }
        if i < 99 {
            if is_active[i + 1] {
                assert(is_active[i]);
            }
        }
    }
    assert(count == n);

    // Derive radii deterministically from constrained types (eliminates forged radii)
    let mut radii: [u64; 100] = [0; 100];
    for i in 0..100 {
        let safe_t = if is_active[i] { types[i] } else { 0 };
        radii[i] = if is_active[i] { ALLOWED_RADII[safe_t] } else { 0 };
    }

    // 2. Coordinate range checks + unit axis orientations for active tori
    for i in 0..100 {
        if is_active[i] {
            for c in 0..3 {
                assert(centers[i][c] >= -MAX_COORD);
                assert(centers[i][c] <= MAX_COORD);
            }
            let dx = orientations[i][0] as i64;
            let dy = orientations[i][1] as i64;
            let dz = orientations[i][2] as i64;
            assert((dx == -1) | (dx == 0) | (dx == 1));
            assert((dy == -1) | (dy == 0) | (dy == 1));
            assert((dz == -1) | (dz == 0) | (dz == 1));
            assert((dx * dx + dy * dy + dz * dz) == 1);
        }
    }

    // 3. Exact 3D Hopf linking (PTA-2) + diameter accumulation
    //    Link distance L_{j,j+1} = R_j + R_{j+1} - 3*R0
    //    Both (p_{j+1}-p_j) . d_j == 0 AND (p_{j+1}-p_j) . d_{j+1} == 0 enforced.
    let mut d_computed: u64 = 0;
    for j in 0..99 {
        if is_active[j] & is_active[j + 1] {
            let dx = centers[j + 1][0] - centers[j][0];
            let dy = centers[j + 1][1] - centers[j][1];
            let dz = centers[j + 1][2] - centers[j][2];
            let dist_sq = (dx * dx + dy * dy + dz * dz) as u64;

            let link_dist: u64 = radii[j] + radii[j + 1] - 3 * R0;
            assert(dist_sq == link_dist * link_dist);

            let mut dot_axes: i64 = 0;
            let mut dot_first: i64 = 0;
            let mut dot_second: i64 = 0;
            for c in 0..3 {
                let diff_c = centers[j + 1][c] - centers[j][c];
                let d0 = orientations[j][c] as i64;
                let d1 = orientations[j + 1][c] as i64;
                dot_axes += d0 * d1;
                dot_first += diff_c * d0;
                dot_second += diff_c * d1;
            }
            assert(dot_axes == 0);
            assert(dot_first == 0);
            assert(dot_second == 0);

            d_computed += link_dist;
        }
    }

    // 4. Disjointness of non-consecutive active tori (PTA-3)
    //    Uses Noir's native checked u64 comparison (saves ~315,000 redundant constraints).
    for i in 0..100 {
        for j in 0..100 {
            if j > i + 1 {
                if is_active[i] & is_active[j] {
                    let dx = centers[j][0] - centers[i][0];
                    let dy = centers[j][1] - centers[i][1];
                    let dz = centers[j][2] - centers[i][2];
                    let dij_sq = (dx * dx + dy * dy + dz * dz) as u64;

                    let bound = radii[i] + radii[j] + 2 * R0;
                    let bound_sq = bound * bound;
                    assert(dij_sq >= bound_sq);
                }
            }
        }
    }

    // 5. Exact prime bounds via in-circuit deterministic Miller-Rabin + composite gap witnesses
    let s: u64 = 2 * ((n as u64) - 1);
    let d: u64 = d_computed;

    assert(ps <= s);
    assert(s - ps <= MAX_S_GAP as u64);
    assert(is_prime_deterministic(ps));
    for k in 0..16 {
        let cand: u64 = ps + (k as u64) + 1;
        let f = s_gap_factors[k];
        let f_safe = if cand <= s { f } else { 2 };
        if cand <= s {
            assert(f >= 2);
            assert(f < cand);
            assert(cand % f_safe == 0);
        }
    }

    assert(pd >= d);
    assert(pd <= MAX_PRIME_BOUND);
    assert(pd - d <= MAX_D_GAP as u64);
    assert(is_prime_deterministic(pd));
    for k in 0..160 {
        let cand: u64 = d + (k as u64);
        let f = d_gap_factors[k];
        let f_safe = if cand < pd { f } else { 2 };
        if cand < pd {
            assert(f >= 2);
            assert(f < cand);
            assert(cand % f_safe == 0);
        }
    }

    // 6. Cryptographic commitments (preserves full ZK over n, d, word, and coordinates)
    assert(word_commit == compute_word_commitment(n, types, word_salt));
    assert(inv_commit == compute_inv_commitment(ps, pd, inv_salt));
}

fn main(
    word_commit: pub Field,
    inv_commit: pub Field,
    centers: [[i64; 3]; 100],
    orientations: [[i8; 3]; 100],
    types: [u32; 100],
    is_active: [bool; 100],
    n: u32,
    ps: u64,
    pd: u64,
    s_gap_factors: [u64; 16],
    d_gap_factors: [u64; 160],
    word_salt: Field,
    inv_salt: Field
) {
    pta_circuit(
        word_commit,
        inv_commit,
        centers,
        orientations,
        types,
        is_active,
        n,
        ps,
        pd,
        s_gap_factors,
        d_gap_factors,
        word_salt,
        inv_salt
    );
}