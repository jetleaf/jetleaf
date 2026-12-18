export type GuideCode = {
  code: string;
  filename?: string;
  language?: string;
};

export type GuideTable = {
  head: string[];
  rows: string[][];
};

export type GuideSection = {
  id: string;
  title: string;
  body: string[];
  code?: GuideCode;
  table?: GuideTable;
  note?: string;
};

export type Guide = {
  slug: string;
  title: string;
  desc: string;
  tags: string[];
  time: string;
  level: string;
  needs?: string[];
  sections: GuideSection[];
  seeAlso: Array<{ label: string; to: string }>;
};
