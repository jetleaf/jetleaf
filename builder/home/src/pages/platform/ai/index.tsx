import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const assistantCode = `
@RestController('/assistant')
class AssistantController {
  final Assistant _assistant;

  AssistantController(this._assistant);

  @PostMapping(path: '/')
  Future<ResponseBody<String>> ask(
    @RequestBody() @Validated() Prompt prompt,
  ) async {
    final answer = await _assistant.answer(prompt.text);
    return ResponseBody.of(HttpStatus.OK, answer);
  }
}
`;

export default function Ai() {
  return (
    <DomainPage
      title="AI"
      description="Use Jetleaf's container, configuration and validation around Dart AI SDKs for OpenAI, Gemini, Anthropic, Ollama and vector stores."
      heading="AI is another dependency."
      lead="Jetleaf does not ship a model client. It gives the client a place to live: configuration, injection, validation and an endpoint."
      intro={[
        'Keep API keys in the environment, bind model settings with @ConfigurationProperty, and register the SDK client as a pod. Controllers validate prompts and delegate to a service. Long-running embedding or indexing belongs in a CLI or scheduled job, not in a request.',
        'The Dart packages cover providers and vector stores: Gemini, OpenAI, Anthropic, Ollama, tokenisation, Qdrant and ChromaDB. Jetleaf supplies the container, configuration and lifecycle around them.',
      ]}
      code={assistantCode}
      codeFilename="lib/assistant_controller.dart"
      jetleaf={[
        'Injecting SDK clients as pods',
        'API keys and model settings through the environment',
        'Request validation before a model call',
        'HTTP endpoints and controller advice',
        'Background embedding and indexing jobs',
        'AOT-compatible wiring for every client',
      ]}
      packages={[
        { name: 'google_generative_ai', desc: 'Google AI Dart SDK for Gemini models.' },
        { name: 'dart_openai', desc: 'OpenAI SDK with typed clients for chat, responses, embeddings and more.' },
        { name: 'openai_dart', desc: 'OpenAI REST and realtime client with type-safe models.' },
        { name: 'anthropic_sdk_dart', desc: 'Anthropic client for Claude, with streaming and tool use.' },
        { name: 'ollama_dart', desc: 'Client for local Ollama chat, generation and embeddings.' },
        { name: 'tiktoken', desc: 'Tokeniser for counting and truncating prompts.' },
        { name: 'qdrant', desc: 'gRPC client for the Qdrant vector database.' },
        { name: 'chromadb', desc: 'Client for the ChromaDB embedding database.' },
      ]}
      limits="Each SDK has its own API and streaming model. Jetleaf does not abstract them. Pick one, wrap it behind your own service interface, and keep the rest of the app independent."
      docs={[
        { label: 'Configuration', to: '/docs/core-concepts/configuration' },
        { label: 'Controllers', to: '/docs/web/controllers' },
        { label: 'Request handling', to: '/docs/web/request-handling' },
      ]}
    />
  );
}
