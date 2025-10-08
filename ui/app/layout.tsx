import './globals.css';
import React from 'react';

export const metadata = { title: 'Eirene', description: 'Volume-based ledger' };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body className="min-h-screen bg-neutral-950 text-neutral-50">{children}</body>
    </html>
  );
}


