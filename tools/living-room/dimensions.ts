import { writeFile } from 'node:fs/promises';
import { livingAssetDimensions } from '../../src/living-assets';

await writeFile(process.argv[2], JSON.stringify(livingAssetDimensions()));
