---
title: Multipart uploads
description: Receive files and form fields with @RequestPart, read MultipartFile and Part, and tune limits, thresholds and storage.
sidebar_position: 10
---

# Multipart uploads

A multipart request carries several parts in one body: files, form fields and metadata. `jetleaf_web` parses it when a `POST` request has a `multipart/*` content type, and binds each part to a controller parameter annotated with `@RequestPart`.

The parser is `IoMultipartResolver`. It reads the whole request body into memory, then keeps small parts in memory and writes larger file parts to a temporary directory. That design matters when you reason about limits and memory use.

## How a multipart request is parsed

A multipart body is a sequence of parts separated by a boundary declared in the `Content-Type` header. Each part has its own headers (name, filename, content type) and its own bytes.

`IoMultipartResolver` first checks `Content-Length` against `max.upload.size`, then `MultipartParser` reads the entire body into one buffer using `buffer-size` chunks. Afterwards, a file part larger than `file.size.threshold` is written to `upload.directory`; smaller parts and all non-file fields stay in memory. `max.upload.size.per.file` is checked after the body has been buffered.

Two consequences:

- A request without `Content-Length` (chunked transfer) is not bounded by `max.upload.size` during parsing.
- Only `POST` requests are parsed. A multipart `PUT` or `PATCH` is not treated as multipart.

## A first upload endpoint

```dart title="lib/upload_controller.dart"
import 'dart:typed_data';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/files')
class UploadController {
  @PostMapping(path: '/upload')
  Future<ResponseBody<Map<String, Object>>> upload(
    @RequestPart(value: 'logo') MultipartFile logo,
    @RequestPart(value: 'caption', required: false) String? caption,
  ) async {
    final filename = logo.getOriginalFilename();
    final bytes = await logo.getInputStream().readAll();

    return ResponseBody.of(HttpStatus.CREATED, {
      'filename': filename,
      'size': bytes.length,
      'caption': caption,
    });
  }
}
```

Call it with `curl`:

```bash title="terminal"
curl -i -X POST http://localhost:8080/files/upload \
  -F 'logo=@logo.png' \
  -F 'caption=Team photo'
```

There is no `consumes`-based rejection: a non-multipart body simply fails during binding or conversion. Parsing only happens for `POST` requests whose content type starts with `multipart/`.

## Required and optional parts

- `required` defaults to `true`, whether or not the Dart type is nullable.
- With `required: false`, a missing `MultipartFile`, `Part`, `Uint8List` or `String` part falls through to the converter branch, which usually fails rather than returning `null`. Treat missing parts as an error and validate in the handler.
- `@RequestPart.maxSize` overrides the global per-file limit for that parameter (it can raise it as well as lower it).
- `@RequestPart.contentType` is declared but not currently enforced.

Supported parameter types are `Part`, `MultipartFile`, `Uint8List`, `String`, and types reachable through a message converter. A JSON part does not bind to a `Map`: there is no per-part converter branch, and the fallback reads the whole request, not the named part. If you need a JSON part, read it as a `String` and decode it yourself.

## Reading a part

`MultipartFile` is one uploaded file. Its full interface is:

```dart title="MultipartFile"
String getName();
String getOriginalFilename();
bool isEmpty();
int getSize();
Future<void> transferTo(OutputStream outputStream);
InputStream getInputStream(); // inherited from InputStreamSource
```

- `getName()` is the form field name.
- `getOriginalFilename()` is the name the client sent. Treat it as untrusted.
- `isEmpty()` is true for a zero-byte upload.
- `getSize()` is the part size in bytes.
- `getInputStream()` returns the same stream instance on every call, so read it once. `readAll()` buffers everything; `transferTo(output)` copies in chunks to an output stream.
- There is no `getBytes()` and no `getContentType()` on `MultipartFile`.

`Part` is the interface for any part, file or field:

```dart title="Part"
String getName();
int getSize();
String? getSubmittedFileName();
Future<void> write(String fileName);
Future<void> delete();
Future<Uint8List> getBytes();
Future<String> getString([Encoding? encoding]);
InputStream getInputStream();
```

`getPart(name)` returns file parts too, and matches the name case-insensitively. `MultipartServerHttpRequest` additionally offers `getFile(name)`, `getFiles(name)`, `getFileMap()`, `getMultiFileMap()`, `getParts()`, `getMaxUploadSize()`, `getMaxUploadSizePerFile()` and `getFileSizeThreshold()`. File lookup is case-sensitive, unlike `getPart`.

## Limits, thresholds and storage

Every multipart setting is optional, and the defaults are in place:

```yaml title="resources/application.yaml"
jetleaf:
  web:
    multipart:
      max.upload.size: 52428800
      max.upload.size.per.file: 10485760
      file.size.threshold: 10240
      buffer-size: 8192
      preserve.file.name: true
      upload.directory: /var/uploads
```

| Property | Default | Meaning |
| --- | --- | --- |
| `max.upload.size` | 50 MB | Total multipart body limit, checked against `Content-Length`. |
| `max.upload.size.per.file` | 10 MB | Limit for a single file part, checked after buffering. |
| `file.size.threshold` | 10 KB | File parts larger than this are written to disk; non-file fields stay in memory. |
| `buffer-size` | 8192 | Read buffer size, in bytes. |
| `preserve.file.name` | `true` | Keep the client file name in the temporary file name (`upload_<epoch>_<name>`); when false, `upload_<epoch>.tmp`. |
| `upload.directory` | Current working directory | Where temporary file parts are written. |
| `charset` | UTF-8 | Encoding for boundary and header parsing. Field values are still decoded as UTF-8. |

Raise the limits deliberately. A 50 MB default is generous for an image and small for a video, and every byte is a resource an unauthenticated client can spend. Because the body is buffered before the per-file check, the total limit is the one that protects memory.

## Testing an upload

`curl` is enough to check the endpoint end to end (see above). In a test, start the app on an ephemeral port and send a multipart body with a boundary. Assert the status and the returned metadata, and add one test that exceeds `max.upload.size`.

## Handling failures

Too-large uploads throw `MaxUploadSizeExceededException` or `MaxUploadSizePerFileExceededException`. A malformed body throws `MultipartParseException`; a missing required part throws `MultipartException`. All of these default to `500`, so map them in advice if you want `413` or `400`:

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

Temporary parts are deleted automatically at the end of dispatch. They can leak only if parsing itself throws after some parts were written to disk, so clean `upload.directory` if you see leftovers.

## Security checklist

- Never use the client file name as the stored path. Generate an id and keep the original name as metadata.
- Do not trust the declared content type. Validate the bytes or decode the file.
- Enforce a size limit per endpoint, not only the global default.
- Store uploads outside the served web root, or serve them through an authorization check.
- Authenticate the endpoint before parsing a large body where possible: filters run before multipart resolution.
- Note that `preserve.file.name: true` embeds the client-supplied name in the temporary file name. Use `false` on hosts where path traversal in temp names is a concern.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Part is `null` | Request is not `POST multipart/*` | Send a multipart `POST` |
| `500` for a part | Parameter is required and the part is missing | Send the part or handle the exception |
| `500` instead of `413` | Upload exceptions default to 500 | Map them in `@RestControllerAdvice` |
| Large file in memory | `getInputStream().readAll()` on a big part | Use `transferTo` |
| `Map` part is empty | JSON parts are not converted per part | Bind it as `String` and decode |
| File written outside the directory | The client filename was used as a path | Generate the stored name |
| Temp files accumulate | A parse error left disk parts behind | Clean the upload directory |
