---
title: Multipart uploads
description: Receive files and form fields with @RequestPart, read MultipartFile and Part, and tune limits, thresholds and storage.
sidebar_position: 10
---

# Multipart uploads

A multipart request carries several parts in one body: files, form fields and
metadata. `jetleaf_web` parses it only when the request has
`Content-Type: multipart/form-data`, resolves each part by name, and binds it to a
controller parameter annotated with `@RequestPart`.

The parser is `IoMultipartResolver`. It reads the request in configurable
buffers, keeps small parts in memory and writes larger files to a temporary
directory, so an upload limit is a real limit rather than a suggestion.

## How a multipart request is parsed

A multipart body is a sequence of parts separated by a boundary declared in the `Content-Type` header. Each part has its own headers (name, filename, content type) and its own bytes.

`IoMultipartResolver` reads the body in `buffer-size` chunks. A part smaller than `file.size.threshold` stays in memory; a larger one is written to `upload.directory`. `max.upload.size` limits the whole body and `max.upload.size.per.file` limits one file part. Parsing happens only for `multipart/form-data`.

## A first upload endpoint

```dart title="lib/upload_controller.dart"
import 'dart:typed_data';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/files')
class UploadController {
  @PostMapping(
    path: '/upload',
    consumes: [MediaType.MULTIPART_FORM_DATA],
  )
  Future<ResponseBody<Map<String, Object>>> upload(
    @RequestPart(value: 'logo') MultipartFile? logo,
    @RequestPart(value: 'metadata') Map<String, dynamic>? metadata,
  ) async {
    final filename = logo?.getOriginalFilename() ?? 'none';
    final bytes = await logo?.getBytes() ?? Uint8List(0);

    return ResponseBody.of(HttpStatus.CREATED, {
      'filename': filename,
      'size': bytes.length,
      'metadata': metadata,
    });
  }
}
```

Call it with `curl`:

```bash title="terminal"
curl -i -X POST http://localhost:8080/files/upload \
  -F 'logo=@logo.png' \
  -F 'metadata={"source":"web"};type=application/json'
```

`consumes` matters. A request with a different `Content-Type` is rejected with
`415 Unsupported Media Type` before the handler runs.

## Required, optional and JSON parts

- Declare a `@RequestPart` parameter nullable when the part is optional.
- `MultipartFile` is for file parts, `Part` for the rest.
- A `Map<String, dynamic>` binds a JSON part when that part declares a JSON content type.
- The part name and the content type come from the client. Validate both.

## Reading a part

A `MultipartFile` is one uploaded file:

```dart title="lib/multipart_file.dart"
String getOriginalFilename();
String? getContentType();
int getSize();
Future<Uint8List> getBytes();
Future<void> transferTo(OutputStream output);
```

- `getOriginalFilename()` is the name the client sent. Treat it as untrusted.
- `getSize()` is the part size in bytes.
- `getBytes()` reads the whole part into memory. Do not use it for large files.
- `transferTo(output)` streams the part to an output stream.

A generic `Part` exposes `getBytes()` and `getSize()` for non-file fields.

## Limits, thresholds and storage

Every multipart setting is optional, and the defaults are in place:

```yaml title="resources/application.yaml"
jetleaf:
  web:
    multipart:
      max.upload.size: 52428800
      max.upload.size.per.file: 10485760
      file.size.threshold: 10240
      buffer-size: 65536
      preserve.file.name: true
      upload.directory: /var/tmp/uploads
```

| Property | Default | Meaning |
| --- | --- | --- |
| `max.upload.size` | 50 MB | Total multipart body limit, in bytes. |
| `max.upload.size.per.file` | 10 MB | Limit for a single file part. |
| `file.size.threshold` | 10 KB | Parts larger than this are written to disk instead of memory. |
| `buffer-size` | 65536 | Read buffer size, in bytes. |
| `preserve.file.name` | `true` | Keep the client file name in the stored part. |
| `upload.directory` | System temp | Where temporary parts are written. |
| `charset` | UTF-8 | Encoding used for text parts. |

Raise the limits deliberately. A 50 MB default is generous for an image and
small for a video, and every byte is a resource an unauthenticated client can
spend.

## Testing an upload

`curl` is enough to check the endpoint end to end:

```bash title="terminal"
curl -i -X POST http://localhost:8080/files/upload \
  -F 'logo=@logo.png' \
  -F 'metadata={"source":"web"};type=application/json'
```

In a test, start the app on an ephemeral port and send a multipart body with a boundary. Assert the status and the returned metadata, and add one test for a request that exceeds a limit.

## Handling failures

Too-large uploads throw `MaxUploadSizeExceededException` or
`MaxUploadSizePerFileExceededException`. A malformed body or a missing required
part fails during binding. Both can be mapped in advice:

```dart title="lib/upload_advice.dart"
@RestControllerAdvice()
class UploadAdvice {
  @ExceptionHandler([ClassType<MaxUploadSizeExceededException>()])
  ResponseBody<Map<String, String>> tooLarge(MaxUploadSizeExceededException ex) =>
      ResponseBody.of(HttpStatus.PAYLOAD_TOO_LARGE, {
        'error': 'too_large',
        'message': ex.message,
      });
}
```

## Security checklist

- Never use the client file name as the stored path. Generate an id and keep the
  original name as metadata.
- Do not trust `getContentType()`. Validate the bytes or decode the file.
- Enforce a size limit per endpoint, not only the global default.
- Store uploads outside the served web root, or serve them through an
  authorization check.
- Authenticate the endpoint before parsing a large body where possible.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `415 Unsupported Media Type` | Request is not multipart or the mapping lacks `consumes` | Send `multipart/form-data` and declare it |
| `400` for a part | Parameter is non-nullable and the part is missing | Make it nullable or send the part |
| `413 Payload Too Large` | A limit was exceeded | Raise the limit deliberately or shrink the upload |
| Large file in memory | `getBytes()` on a big part | Use `transferTo` or stream the part |
| File written outside the directory | The client filename was used as a path | Generate the stored name |
| Temp files accumulate | The upload directory is never cleaned | Move or delete parts after processing |

## Related documentation

- [Web overview](./overview.md)
- [Request handling](./request-handling.md)
- [Responses](./responses.md)
- [Middleware](./middleware.md)
