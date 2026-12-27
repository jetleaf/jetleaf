import 'package:jetleaf_security/jwt.dart';

// A fixed 2048-bit RSA key generated once with PointyCastle and embedded so the
// vectors are deterministic. It is a throwaway test key, never a real one.
const rsaN =
    '4trBlzsOE3Exv1o2HD0XWC-O9ZYZxoAegN9Ks2lUux83Mud7WAC0zpFyeM9NEPtR0M6Q'
    'O6AtavR4CzBe_H5NZFJhbNM_Qbwp9cmumwT4b4kE-lE85jaYXOlrYisZy-nezgy7BWd'
    'gEXrUresA0i5iLSzt3JF2ZlWYrW2fU0bVYVy1H0FDTzLKneKGrGr45OzlMwfGX3OXZD'
    'PWuTrDDf6zDIWmC6q4TBYUVz8tUvJ3BTP38aRJv9bBK-iBR0evvHGVTeUVUdMHNh48e'
    '3dIAYpLcprfqLX1gBHCHIUw5hKKd7hN5WwsiCHIqmKdLkIgr9ei8-bT7Sfel7lNwgnl'
    'OLBafw';
const rsaE = 'AQAB';
const rsaD =
    'malkCHRQDItYDy2kCWy4K1vLkj6iJvsRrmmRyAVJB5cVZL23ptyTnHiY-Ywxv5b8zFuf'
    'B0Rwf0opJisVrCJBefrzUyukZXp3Ua3TP94WCjbd0FDG14mTmxvhSRW4248HBLtK01Y6'
    'lJyHA2dznuscRU1xsT423QqN6KugiGAqmU9URYEyipOLrby87Ga9iH26_WQsOcwPwcj_'
    'Sd1sPgeZNllx2VV6eBx-L-6f7lnZjnjlCFrGND6O05hZvlIGOqV_0ROEKHIBtad_LtsK'
    '0XaFwGbJK9ckIfaj1CFic6NSjYIt8T9xLpHOl4uoa9ORonMAWPfh0twGGNJLkf_jeHSD'
    'AQ';
const rsaP =
    '8nVk6bwY84L0CqqnzkGfWo3wVcZb3ZoXBKrDsu-lJ9Vx0hsKmDVaHomLP3ZwhioU3tVK'
    'tW3JU8-6LIVs__xGPsRkFj9kEURTygwjk5hCpRhH7cAodFMLIAfegiKNyeesbOu5HXEE'
    'h5cluqW0XlrvbxVGeynEjOYeQJZimc2IVw8';
const rsaQ =
    '74ZCcfU9a4MlmYa_MBYRCgzaTWi9_DxKfMiXIyb0a-bVl2VB2cs310h8J0UhVfsUGQ6x'
    '-zS6yF70K8BbMNqhA0XOMftI11v8PosKes86sMkRDk_kYDrCC0BPc1wZFbjZHGxELxKr'
    'CqzCoPq2phvbrx4ywucbwlN9OShzRQEARZE';

/// The fixed RSA test key with public and private components.
JwtRsaKey rsaKey() => JwtRsaKey(
      n: JwtBase64Url.decodeInteger(rsaN),
      e: JwtBase64Url.decodeInteger(rsaE),
      d: JwtBase64Url.decodeInteger(rsaD),
      p: JwtBase64Url.decodeInteger(rsaP),
      q: JwtBase64Url.decodeInteger(rsaQ),
    );

/// Private scalar for the secp256k1 fixture (the generator itself, `d = 1`).
final BigInt secp256k1D = BigInt.one;

/// Public x coordinate of the secp256k1 generator.
final BigInt secp256k1X =
    JwtBase64Url.decodeInteger('eb5mfvncu6xVoGKVzocLBwKb_NstzijZWfKBWxb4F5g');

/// Public y coordinate of the secp256k1 generator.
final BigInt secp256k1Y =
    JwtBase64Url.decodeInteger('SDradyajxGVdpPv8DhEIqP0XtEimhVQZnEfQj_sQ1Lg');
