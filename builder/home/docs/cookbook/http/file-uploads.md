---
title: Accept a file upload
description: A multipart endpoint with @RequestPart, size limits in configuration, and the validation a client filename cannot give you.
---

# Accept a file upload

**The problem.** A client posts a file and some metadata, and you need to reject oversized or empty uploads without trusting anything the client says.

**What you need.** `jetleaf`, `jetleaf_web`, and a multipart request.

## The solution

```dart title="lib/upload_controller.dart"
@RestController('/files')
class UploadController {
  @PostMapping(
    path: '/upload',
    consumes: [MediaType.MULTIPART_FORM_DATA],
  )
  Future<ResponseBody<Map<String, Object>>> upload(
    @RequestPart(value: 'file') MultipartFile? file,
    @RequestPart(value: 'metadata') Map<String, dynamic>? metadata,
  ) async {
    if (file == null || file.getSize() == 0) {
      return ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': 'empty_file'});
    }

    final bytes = await file.getBytes();

    return ResponseBody.of(HttpStatus.CREATED, {
      'name': file.getOriginalFilename(),
      'size': bytes.length,
      'metadata': metadata,
    });
  }
}
```

```yaml title="resources/application.yaml"
jetleaf:
  web:
    multipart:
      max.upload.size: 52428800
      max.upload.size.per.file: 10485760
```

```bash title="terminal"
curl -i -X POST http://localhost:8080/files/upload \
  -F 'file=@logo.png' \
  -F 'metadata={"source":"web"};type=application/json'
```

## Why it works

- `consumes` gates the request on its content type. A non-multipart request gets `415` before your handler runs.
- The multipart resolver enforces the total and per-file limits while reading the body. A client cannot bypass them by lying about the size.
- The part parameters are nullable because a part is optional at the HTTP level. Validate them yourself.
- `getSize()` and `getOriginalFilename()` come from the client. Treat both as untrusted.
- `getBytes()` is fine for small files. For large ones, stream the part to storage so the whole file is not in memory.
- The filename is returned here for demonstration. Do not use it as a storage path.

## Variation: store it safely

Generate the stored name, keep the original as metadata, and write outside the served web root:

```dart title="lib/upload_controller.dart"
final id = Uuid().v4();
final target = File('${uploadDir.path}/$id');

await target.writeAsBytes(await file.getBytes());

return ResponseBody.of(HttpStatus.CREATED, {
  'id': id,
  'originalName': file.getOriginalFilename(),
});
```

Validate the content type by inspecting the bytes, not the header, before you serve the file back.
