// @vitest-environment jsdom
import React from 'react';
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { CompanyTagline } from '@/components/ui/CompanyTagline';
import { COMPANY_TAGLINE } from '@/lib/branding/tagline';

afterEach(() => cleanup());

describe('company tagline', () => {
  it('keeps the official wording byte-for-byte: lowercase, spaces, final period', () => {
    expect(COMPANY_TAGLINE).toBe('architecture curated to your style.');
    expect(COMPANY_TAGLINE).not.toContain('"');
    expect(COMPANY_TAGLINE[0]).toBe('a');
  });

  it('renders italic, without quotation marks, smaller than a headline', () => {
    const { container } = render(React.createElement(CompanyTagline));
    const element = screen.getByText('architecture curated to your style.');
    expect(element.tagName).toBe('P');
    expect(element.className).toContain('italic');
    expect(element.textContent).not.toContain('"');
    expect(container.querySelector('p')?.className).toContain('text-xs');
  });

  it('uses the dark variant on dark branding areas', () => {
    render(React.createElement(CompanyTagline, { variant: 'dark' }));
    expect(screen.getByText('architecture curated to your style.').className).toContain('text-white/85');
  });
});
