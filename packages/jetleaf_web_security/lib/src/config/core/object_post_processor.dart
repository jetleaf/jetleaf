/// {@template object_post_processor}
/// Interception point for every security object created during chain
/// configuration.
///
/// A chain is assembled from many small objects: filters, context
/// repositories, authorization managers, entry points and denial handlers.
/// Without a universal hook, an application that needs a subclass, wrapper or
/// instrumented version of one of them has to fork the builder. An
/// `ObjectPostProcessor` receives each object immediately after construction
/// and may return the same instance, a decorated one, or a completely
/// different implementation of the same contract.
///
/// ### Contract and invariants
/// - [postProcess] is called exactly once for each object the builder
///   constructs during one build.
/// - The returned value replaces the original everywhere downstream; the
///   builder never keeps a reference to the input after processing it.
/// - Returning an object that does not satisfy the requested contract is an
///   error: the builder rejects it instead of letting a runtime cast fail
///   later.
/// - Objects supplied by the application itself (custom filters, shared Pods)
///   are not post-processed again, because the application already owns them.
///
/// ### Type parameters
/// | Name | Meaning |
/// | --- | --- |
/// | `T` | The contract being processed, commonly `Object` for a universal processor or a concrete filter type for a specialized one. |
///
/// ### Example
/// ```dart
/// final class TaggingPostProcessor implements ObjectPostProcessor<Object> {
///   const TaggingPostProcessor();
///
///   @override
///   Object postProcess(Object object) => object;
/// }
/// ```
///
/// ### See also
/// - [ObjectPostProcessorImpl] - the no-op default.
/// {@endtemplate}
abstract interface class ObjectPostProcessor<T extends Object> {
  /// Returns the object to use in place of [object].
  ///
  /// ### Parameters
  /// - [object]: The freshly constructed security object.
  ///
  /// ### Returns
  /// The object to install. Returning [object] leaves it unchanged; returning
  /// another instance of the same contract replaces it.
  ///
  /// ### Notes
  /// Implementations must not return `null`: the builder always needs a value.
  T postProcess(T object);
}

/// {@template object_post_processor_impl}
/// The default [ObjectPostProcessor] that returns every object unchanged.
///
/// Use it when no customization is configured, or as the base of a decorator
/// that only handles a subset of the objects it sees.
///
/// ### Example
/// ```dart
/// const processor = ObjectPostProcessorImpl<Object>();
/// final same = processor.postProcess(filter);
/// ```
///
/// ### See also
/// - [ObjectPostProcessor]
/// {@endtemplate}
class ObjectPostProcessorImpl<T extends Object> implements ObjectPostProcessor<T> {
  /// {@macro object_post_processor_impl}
  const ObjectPostProcessorImpl();

  @override
  T postProcess(T object) => object;
}
