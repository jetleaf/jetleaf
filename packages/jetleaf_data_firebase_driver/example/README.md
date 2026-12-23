# Firebase driver example

A runnable check of the Firestore and Realtime Database transports against a
real project or the Firebase emulator suite.

```bash
dart run example/main.dart
```

Without configuration the example prints what to set and exits successfully:

```
FIREBASE_PROJECT_ID is not set. Skipping the live example.
Set these variables to run it:
  FIREBASE_PROJECT_ID=your-project
  GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json
  FIREBASE_DATABASE_URL=https://your-project-default-rtdb.firebaseio.com
```

To run it live, export the variables above (the database URL is optional when
the project id lets the driver derive the default Realtime host) and, for a
local emulator, also:

```bash
export FIRESTORE_EMULATOR_HOST=localhost:8080
export FIREBASE_DATABASE_EMULATOR_HOST=localhost:9000
```

The example then reads `example/doc` from Firestore and `example` from the
Realtime Database, printing `null`-safe results. It exits non-zero only when a
configured request fails.
