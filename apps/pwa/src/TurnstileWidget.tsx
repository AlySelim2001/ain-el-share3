import { useEffect, useRef } from 'react';

declare global {
  interface Window {
    __TURNSTILE_TOKEN__?: string;
    turnstile?: {
      render: (
        el: HTMLElement,
        opts: {
          sitekey: string;
          callback: (token: string) => void;
          'expired-callback'?: () => void;
          'error-callback'?: () => void;
        }
      ) => string;
      remove: (widgetId: string) => void;
    };
  }
}

export function TurnstileWidget() {
  const ref = useRef<HTMLDivElement | null>(null);
  const siteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY as string | undefined;

  useEffect(() => {
    if (!siteKey || !navigator.onLine || !ref.current) return;

    let widgetId: string | null = null;
    const renderWidget = () => {
      if (!ref.current || !window.turnstile || widgetId) return;
      widgetId = window.turnstile.render(ref.current, {
        sitekey: siteKey,
        callback: (token) => {
          window.__TURNSTILE_TOKEN__ = token;
        },
        'expired-callback': () => {
          window.__TURNSTILE_TOKEN__ = '';
        },
        'error-callback': () => {
          window.__TURNSTILE_TOKEN__ = '';
        },
      });
    };

    const existing = document.querySelector('script[data-turnstile="1"]');
    if (!existing) {
      const s = document.createElement('script');
      s.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
      s.async = true;
      s.defer = true;
      s.dataset.turnstile = '1';
      s.onload = renderWidget;
      document.head.appendChild(s);
    } else if (window.turnstile) {
      renderWidget();
    }

    return () => {
      if (widgetId && window.turnstile) {
        window.turnstile.remove(widgetId);
      }
      window.__TURNSTILE_TOKEN__ = '';
    };
  }, [siteKey]);

  if (!siteKey) return null;
  return <div ref={ref} style={{ marginBlock: '12px' }} />;
}
