import { Composition } from "remotion";
import { NogmVideo } from "./NogmVideo";

export const FPS = 30;
export const SCENE = 9 * FPS;

export const RemotionRoot: React.FC = () => (
  <Composition
    id="NogmElMilad"
    component={NogmVideo}
    durationInFrames={SCENE * 6}
    fps={FPS}
    width={1080}
    height={1920}
  />
);
