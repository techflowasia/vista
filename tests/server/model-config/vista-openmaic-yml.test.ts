/**
 * Vista's model configuration file (vista.openmaic.yml) loads, and resolves to
 * the providers and slots Vista's legacy environment variables produced before
 * upstream retired them (#2423). Placeholder values only: the test reads the
 * repository's file, never a real .env.
 */
import path from 'node:path';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { loadDeploymentLayer } from '@/lib/server/model-config/deployment-layer';
import { resolveSlot } from '@/lib/server/model-config/resolve-slot';

const ENV = {
  OPENAI_API_KEY: 'test-openai-key',
  OPENAI_BASE_URL: 'https://chat.example.test/v1',
  OPENROUTER_API_KEY: 'test-openrouter-key',
  OPENROUTER_BASE_URL: 'https://openrouter.ai/api/v1',
  TTS_OPENROUTER_API_KEY: 'test-openrouter-key',
  TTS_OPENROUTER_BASE_URL: 'https://openrouter.ai/api/v1',
  IMAGE_OPENROUTER_API_KEY: 'test-openrouter-key',
  IMAGE_OPENROUTER_BASE_URL: 'https://openrouter.ai/api/v1',
  VIDEO_OPENROUTER_API_KEY: 'test-openrouter-key',
  VIDEO_OPENROUTER_BASE_URL: 'https://openrouter.ai/api/v1',
  WEB_SEARCH_CLAUDE_API_KEY: 'test-claude-key',
  WEB_SEARCH_CLAUDE_BASE_URL: 'https://search.example.test/v1',
};

beforeEach(() => {
  vi.stubEnv('OPENMAIC_CONFIG', path.resolve('vista.openmaic.yml'));
  for (const name of ['DEFAULT_MODEL', 'MODEL_ROUTES', 'MODEL_FALLBACK', 'DEFAULT_IMAGE_PROVIDER'])
    vi.stubEnv(name, '');
  for (const [name, value] of Object.entries(ENV)) vi.stubEnv(name, value);
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe('vista.openmaic.yml', () => {
  it('declares the providers the legacy Vista environment configured', () => {
    const { layer, legacy } = loadDeploymentLayer();
    expect(legacy).toBe(false);
    const providers = layer!.config.providers!;
    expect(Object.keys(providers).sort()).toEqual([
      'claude',
      'openai',
      'openai-image',
      'openrouter',
      'openrouter-image',
      'openrouter-tts',
      'openrouter-video',
    ]);
    expect(providers.openai).toEqual({
      preset: 'openai',
      apiKey: ENV.OPENAI_API_KEY,
      baseUrl: ENV.OPENAI_BASE_URL,
      models: ['mittr-1-0-max', 'mittr-luna', 'mittr-1-0'],
    });
    expect(providers['openrouter-tts']).toMatchObject({
      preset: 'openrouter-tts',
      apiKey: ENV.TTS_OPENROUTER_API_KEY,
      baseUrl: ENV.TTS_OPENROUTER_BASE_URL,
    });
    expect(providers.claude).toMatchObject({
      preset: 'claude',
      baseUrl: ENV.WEB_SEARCH_CLAUDE_BASE_URL,
      models: ['claude-opus-5'],
    });
    // Kept as the legacy configuration had it: no list, only the adapter default.
    expect(providers['openai-image'].models).toBeUndefined();
  });

  it('resolves each slot to the same provider and model as the legacy defaults', () => {
    const { layer } = loadDeploymentLayer();
    const effective = (slot: Parameters<typeof resolveSlot>[0]) => {
      const resolution = resolveSlot(slot, [layer!]);
      return resolution.status === 'assigned'
        ? `${resolution.providerId}:${resolution.modelId}`
        : resolution.status;
    };
    expect(effective('llm')).toBe('openai:mittr-1-0-max');
    expect(effective('course.outline')).toBe('openai:mittr-1-0-max');
    expect(effective('course.content')).toBe('openai:mittr-1-0-max');
    expect(effective('agent')).toBe('disabled');
    expect(effective('tts')).toBe('openrouter-tts:google/gemini-3.8-flash-lite-tts');
    expect(effective('image')).toBe('openrouter-image:google/gemini-3.1-flash-lite-image');
    expect(effective('video')).toBe('openrouter-video:google/veo-3.1');
    expect(effective('webSearch')).toBe('claude:claude-opus-5');
  });

  it('stops at startup when a variable it names is unset', () => {
    vi.stubEnv('OPENROUTER_API_KEY', '');
    expect(() => loadDeploymentLayer()).toThrow(/OPENROUTER_API_KEY is not set/);
  });
});
