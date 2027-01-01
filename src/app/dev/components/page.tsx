import { notFound } from 'next/navigation';
import Showcase from './component-showcase';

export default function ComponentsPage() {
  if (process.env.NODE_ENV !== 'development') notFound();
  return <Showcase />;
}
