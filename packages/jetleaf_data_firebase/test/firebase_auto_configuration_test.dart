// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:test/test.dart';

void main() {
  test('the pod name is owned by the configuration', () {
    expect(FirebaseAutoConfiguration.NAME, 'jetleaf.data.firebase.configuration');
  });

  test('creating the configuration registers the Firebase package name', () {
    DataPackageNames.register('data_firebase', 'cleared_for_test');

    FirebaseAutoConfiguration();

    expect(DataPackageNames.get('data_firebase'), 'jetleaf_data_firebase');
  });

  test('registration is idempotent', () {
    FirebaseAutoConfiguration();
    FirebaseAutoConfiguration();

    expect(DataPackageNames.get('data_firebase'), 'jetleaf_data_firebase');
  });
}
