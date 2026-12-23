import React from 'react';
import { COMPANY_TAGLINE } from '@/lib/branding/tagline';

interface CompanyTaglineProps {
  /** `dark` for light-on-dark branding areas; `light` for text on light surfaces. */
  variant?: 'dark' | 'light';
  className?: string;
}

/**
 * Renders the official company tagline exactly as defined in
 * `lib/branding/tagline.ts` — lowercase, italic, final period, no quotes.
 * Always smaller than the primary company name or logo it sits under.
 */
export const CompanyTagline: React.FC<CompanyTaglineProps> = ({
  variant = 'light',
  className = '',
}) => (
  <p
    className={`italic leading-snug ${
      variant === 'dark' ? 'text-xs text-white/85' : 'text-xs text-ink-secondary'
    } ${className}`}
  >
    {COMPANY_TAGLINE}
  </p>
);
