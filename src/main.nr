
mod primes;

global MAX_N: u32 = 100;
global R0: u64 = 500;
global NUM_NONCONSECUTIVE: u32 = 4851;

fn compute_max(a: u64, b: u64) -> u64 {
    if a > b { a } else { b }
}

fn constrain_nonnegative_u64(value: u64, bits: [bool; 64]) {
    let mut sum: u64 = 0;
    let mut base: u64 = 1;
    for i in 0..64 {
        let b: u64 = if bits[i] { 1 } else { 0 };
        sum = sum + b * base;
        if i != 63 {
            base = base * 2;
        }
    }
    assert(sum == value);
}

fn main(
    N: pub u64,
    centers: [[i64; 3]; 100],
    orientations: [[i8; 3]; 100],
    types: [u32; 100],
    radii: [u64; 100],
    is_active: [bool; 100],
    n: u32,
    s: u64,
    d: u64,
    ps: u64,
    pd: u64,
    i_s: u32,
    i_d: u32,
    nonconsecutive_diff_bits: [[bool; 64]; 4851]
) {
    // 1. count active = n
    let mut count: u32 = 0;
    for i in 0..100 {
        if is_active[i] { count = count + 1; }
    }
    assert(count == n);

    // 2. s = 2*(n-1)
    assert(s == 2 * (n as u64 - 1));

    // 3. orientation check (only active)
    for i in 0..100 {
        if is_active[i] {
            let dx = orientations[i][0] as i64;
            let dy = orientations[i][1] as i64;
            let dz = orientations[i][2] as i64;
            assert((dx == -1) | (dx == 0) | (dx == 1));
            assert((dy == -1) | (dy == 0) | (dy == 1));
            assert((dz == -1) | (dz == 0) | (dz == 1));
            assert((dx*dx + dy*dy + dz*dz) == 1);
        }
    }

    // 4. Hopf linking + diameter
    let mut d_computed: u64 = 0;
    for j in 0..(100 - 1) {
        if is_active[j] & is_active[j+1] {
            let dx = centers[j+1][0] - centers[j][0];
            let dy = centers[j+1][1] - centers[j][1];
            let dz = centers[j+1][2] - centers[j][2];
            let dist_sq = (dx*dx + dy*dy + dz*dz) as u64;

            let r_max = compute_max(radii[j], radii[j+1]);
            assert(dist_sq == r_max * r_max);

            let mut dot_axes: i64 = 0;
            for c in 0..3 {
                dot_axes = dot_axes + (orientations[j][c] as i64) * (orientations[j+1][c] as i64);
            }
            assert(dot_axes == 0);

            let mut dot_trans: i64 = 0;
            for c in 0..3 {
                let diff_c = centers[j+1][c] - centers[j][c];
                dot_trans = dot_trans + diff_c * (orientations[j+1][c] as i64);
            }
            assert(dot_trans == 0);

            d_computed = d_computed + r_max;
        }
    }
    assert(d == d_computed);

    // 5. disjointness non-consecutive active pairs
    let mut pair_idx: u32 = 0;
    for i in 0..100 {
        for j in 0..100 {
            if j > i + 1 {
                if is_active[i] & is_active[j] {
                    let dx = centers[j][0] - centers[i][0];
                    let dy = centers[j][1] - centers[i][1];
                    let dz = centers[j][2] - centers[i][2];
                    let dij_sq = (dx*dx + dy*dy + dz*dz) as u64;

                    let bound = radii[i] + radii[j] + 2 * R0;
                    let bound_sq = bound * bound;

                    let diff = dij_sq - bound_sq;
                    constrain_nonnegative_u64(diff, nonconsecutive_diff_bits[pair_idx]);
                    pair_idx = pair_idx + 1;
                }
            }
        }
    }

    // 6. prime lookup + bounds
    assert(i_s < primes::PRIME_TABLE_SIZE);
    assert(primes::PRIME_TABLE[i_s] == ps);
    assert(i_d < primes::PRIME_TABLE_SIZE);
    assert(primes::PRIME_TABLE[i_d] == pd);
    assert(ps <= s);
    if i_s + 1 < primes::PRIME_TABLE_SIZE {
        assert(primes::PRIME_TABLE[i_s + 1] > s);
    }
    assert(pd >= d);
    if i_d > 0 {
        assert(primes::PRIME_TABLE[i_d - 1] < d);
    }

    // 7. product check
    assert(ps * pd == N);
}
