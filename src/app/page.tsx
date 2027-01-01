import { HomeScreen } from '@/features/home/components/home-screen';
import { DialRings } from '@/features/home/components/dial-rings';

export default function Home() {
  return <HomeScreen dial={<DialRings />} />;
}
