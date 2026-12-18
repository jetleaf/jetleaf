import { guidesOne } from './guides-one';
import { guidesTwo } from './guides-two';
import type { Guide } from './guide-types';

export type { Guide, GuideCode, GuideSection, GuideTable } from './guide-types';

export const guides: Guide[] = [...guidesOne, ...guidesTwo];

export function getGuide(slug: string): Guide | undefined {
  return guides.find((guide) => guide.slug === slug);
}
