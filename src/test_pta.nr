use crate::primes;

global R0: u64 = 500;

fn compute_max(a: u64, b: u64) -> u64 {
    if a > b { a } else { b }
}

fn constrain_nonnegative_u64(value: u64, bits: [bool; 64]) {
    let mut sum: u64 = 0;
    let mut base: u64 = 1;
    for i in 0..64 {
        let b: u64 = if bits[i] { 1 } else { 0 };
        sum = sum + b * base;
        if i != 63 { base = base * 2; }
    }
    assert(sum == value);
}

fn verify_circuit(
    N: u64,
    centers: [[i64; 3]; 5],
    orientations: [[i8; 3]; 5],
    types: [u32; 5],
    radii: [u64; 5],
    is_active: [bool; 5],
    n: u32,
    s: u64,
    d: u64,
    ps: u64,
    pd: u64,
    i_s: u32,
    i_d: u32,
    nonconsecutive_diff_bits: [[bool; 64]; 6]
) {
    let mut count: u32 = 0;
    for i in 0..5 { if is_active[i] { count += 1; } }
    assert(count == n);
    assert(s == 2 * (n as u64 - 1));

    for i in 0..5 {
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

    let mut d_comp: u64 = 0;
    for j in 0..4 {
        if is_active[j] & is_active[j+1] {
            let dx = centers[j+1][0] - centers[j][0];
            let dy = centers[j+1][1] - centers[j][1];
            let dz = centers[j+1][2] - centers[j][2];
            let dist_sq = (dx*dx + dy*dy + dz*dz) as u64;
            let r_max = compute_max(radii[j], radii[j+1]);
            assert(dist_sq == r_max * r_max);

            let mut dot_axes: i64 = 0;
            for c in 0..3 { dot_axes += (orientations[j][c] as i64) * (orientations[j+1][c] as i64); }
            assert(dot_axes == 0);

            let mut dot_trans: i64 = 0;
            for c in 0..3 { dot_trans += (centers[j+1][c] - centers[j][c]) * (orientations[j+1][c] as i64); }
            assert(dot_trans == 0);

            d_comp += r_max;
        }
    }
    assert(d == d_comp);

    let pairs: [(u32, u32); 6] = [(0,2),(0,3),(0,4),(1,3),(1,4),(2,4)];
    let mut p_idx: u32 = 0;
    for k in 0..6 {
        let (i,j) = pairs[k];
        if is_active[i] & is_active[j] {
            let dx = centers[j][0] - centers[i][0];
            let dy = centers[j][1] - centers[i][1];
            let dz = centers[j][2] - centers[i][2];
            let dij_sq = (dx*dx + dy*dy + dz*dz) as u64;
            let bound = radii[i] + radii[j] + 2 * R0;
            let bound_sq = bound * bound;
            let diff = dij_sq - bound_sq;
            constrain_nonnegative_u64(diff, nonconsecutive_diff_bits[p_idx]);
            p_idx += 1;
        }
    }

    assert(i_s < primes::PRIME_TABLE_SIZE);
    assert(primes::PRIME_TABLE[i_s] == ps);
    assert(i_d < primes::PRIME_TABLE_SIZE);
    assert(primes::PRIME_TABLE[i_d] == pd);
    assert(ps <= s);
    if i_s + 1 < primes::PRIME_TABLE_SIZE { assert(primes::PRIME_TABLE[i_s + 1] > s); }
    assert(pd >= d);
    if i_d > 0 { assert(primes::PRIME_TABLE[i_d - 1] < d); }
    assert(ps * pd == N);
}

#[test]
fn test_secure_embedding() {
    let types = [0, 1, 0, 0, 0];
    let centers = [
        [0, 0, 0],
        [2000, 0, 0],
        [4000, 0, 0],
        [0, 0, 0],
        [0, 0, 0]
    ];
    let orientations = [
        [0, 0, 1],
        [0, 1, 0],
        [0, 0, 1],
        [0, 0, 0],
        [0, 0, 0]
    ];
    let is_active = [true, true, true, false, false];
    let radii = [1000, 2000, 1000, 0, 0];
    let n = 3;
    let s = 4;
    let d = 4000;
    let ps = 3;
    let pd = 4001;
    let N = ps * pd;
    let i_s = 1;
    let i_d = 550;

    let diff: u64 = 7_000_000;
    let mut bits_arr = [[false; 64]; 6];
    let mut temp = diff;
    for k in 0..64 {
        bits_arr[0][k] = (temp % 2) != 0;
        temp /= 2;
    }

    verify_circuit(N, centers, orientations, types, radii, is_active, n, s, d, ps, pd, i_s, i_d, bits_arr);
}
