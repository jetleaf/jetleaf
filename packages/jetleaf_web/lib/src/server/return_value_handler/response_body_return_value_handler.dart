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

import 'package:jetleaf_core/lang.dart';

import '../../annotation/core.dart';
import '../../converter/http_message_converters.dart';
import '../../exception/exceptions.dart';
import '../../http/http_body.dart';
import '../../http/http_status.dart';
import '../../http/media_type.dart';
import '../../utils/web_utils.dart';
import '../server_http_request.dart';
import '../server_http_response.dart';
import '../handler_method.dart';
import './return_value_handler.dart';

/// {@template response_body_return_value_handler}
/// Jetleaf’s [ReturnValueHandler] responsible for processing
/// controller methods that return a [ResponseBody] instance.
///
/// This handler bridges the gap between the framework’s response abstraction
/// and the underlying [HttpMessageConverters], allowing arbitrary Dart objects
/// to be written to the HTTP response stream using proper content negotiation.
///
/// ### Overview
/// The `ResponseBodyReturnValueHandler` is used exclusively by
/// `@RestController` classes that return a [ResponseBody].  
/// It delegates the serialization process to the configured
/// [HttpMessageConverters], ensuring proper `Content-Type` handling,
/// encoding, and HTTP status propagation.
///
/// ### Responsibilities
/// - Detects and handles `ResponseBody` return values  
/// - Selects an appropriate [HttpMessageConverter] based on response type and
///   client `Accept` headers  
/// - Applies the status code defined in [ResponseBody.status]  
/// - Writes serialized output to the [ServerHttpResponse]
///
/// ### Example
/// ```dart
/// @RestController()
/// class UserController {
///   @Get('/users/{id}')
///   ResponseBody getUser(@PathVariable('id') String id) {
///     final user = userService.findById(id);
///     if (user == null) {
///       return ResponseBody.of('User not found', HttpStatus.NOT_FOUND);
///     }
///     return ResponseBody.of(user, HttpStatus.OK);
///   }
/// }
/// ```
///
/// **Resulting Response:**
/// ```http
/// HTTP/1.1 200 OK
/// Content-Type: application/json
///
/// { "id": "42", "name": "Alice" }
/// ```
///
/// ### Design Notes
/// - Only applies to controllers annotated with [RestController].  
/// - Delegates serialization to the first compatible [HttpMessageConverter].  
/// - Throws [HttpMediaTypeNotSupportedException] if no suitable converter
///   is available for the given object and content type.
/// - Uses client `Accept` headers to select the most appropriate response format.
///
/// ### Related Components
/// - [JsonReturnValueHandler] — serializes plain object responses to JSON  
/// - [StringReturnValueHandler] — writes plain text responses  
/// - [VoidReturnValueHandler] — handles void or null return types
/// {@endtemplate}
final class ResponseBodyReturnValueHandler implements ReturnValueHandler {
  /// The configured HTTP message converters responsible for serializing
  /// response objects into various media types.
  final HttpMessageConverters _converters;

  /// {@macro response_body_return_value_handler}
  ResponseBodyReturnValueHandler(this._converters);

  @override
  bool canHandle(Method? method, Object? returnValue, ServerHttpRequest request) {
    if (method != null && method.getDeclaringClass().hasDirectAnnotation<RestController>() && returnValue is ResponseBody) {
      return true;
    }

    return returnValue is ResponseBody;
  }

  @override
  List<Object?> equalizedProperties() => [ResponseBodyReturnValueHandler];

  @override
  // A REST ResponseBody is JSON data. Advertising HTML, XML, YAML or plain text
  // lets a browser's Accept header pick an incompatible converter and turn a
  // normal response into a 500. HTML views belong to PageViewReturnValueHandler.
  List<MediaType> getSupportedMediaTypes() => [
    MediaType.APPLICATION_JSON,
    MediaType('application', 'vnd.api+json'),
  ];

  @override
  Future<void> handleReturnValue(Object? returnValue, Method? method, ServerHttpRequest request, ServerHttpResponse response, HandlerMethod? hm) async {
    if (returnValue == null) {
      if (response.getStatus() != null) {
        return;
      }
      
      response.setStatus(HttpStatus.NO_CONTENT);
      return;
    }

    final body = returnValue as ResponseBody;
    response.setStatus(body.status);

    // Apply any headers carried by the ResponseBody (e.g. Content-Type) onto the
    // response. These take precedence over content negotiation defaults.
    final bodyHeaders = body.getHeaders();
    if (bodyHeaders != null) {
      for (final name in bodyHeaders.getHeaderNames()) {
        final value = bodyHeaders.getFirst(name);
        response.getHeaders().set(name, value);
      }
    }

    final valueToWrite = body.getBody();

    if (valueToWrite == null) {
      return tryWith(response.getBody(), (stream) => stream.flush());
    }
    
    final valueClass = Class.forObject(valueToWrite);
    final contentType = _resolveContentType(request, response, valueClass);
    final writer = _converters.findWritable(valueClass, contentType);

    if (writer == null) {
      throw HttpMediaTypeNotSupportedException('No suitable HttpMessageConverter found for type ${valueClass.getName()} and content type $contentType');
    }

    return writer.write(valueToWrite, contentType, response);
  }

  /// Picks the most appropriate content type for [valueClass]:
  /// 1. The response's existing Content-Type, if any.
  /// 2. The first request `Accept` media type (ignoring `*/*`) that a registered
  ///    converter can write — honors `Accept: text/html` for String HTML pages while
  ///    keeping JSON semantics for API payloads.
  /// 3. Falls back to `application/json`.
  MediaType _resolveContentType(ServerHttpRequest request, ServerHttpResponse response, Class valueClass) {
    final existing = response.getHeaders().getContentType();
    if (existing != null) {
      return existing;
    }

    final accepted = request
      .getHeaders()
      .getAccept()
      .where((mediaType) => mediaType.getMimeType() != '*/*')
      .toList();

    for (final mediaType in accepted) {
      if (_converters.findWritable(valueClass, mediaType) != null) {
        response.getHeaders().setContentType(mediaType);
        return mediaType;
      }
    }

    return WebUtils.resolveMediaTypeAsJson(response);
  }
}