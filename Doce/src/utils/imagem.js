import sharp from 'sharp';
import { readFile, writeFile } from 'node:fs/promises';

export async function comprimirImagem(caminho) {
  const buffer = await readFile(caminho);
  const metadata = await sharp(buffer).metadata();
  const pipeline = sharp(buffer).resize({ width: 800, withoutEnlargement: true });

  if (metadata.format === 'jpeg' || metadata.format === 'jpg') {
    pipeline.jpeg({ quality: 82, mozjpeg: true });
  } else if (metadata.format === 'webp') {
    pipeline.webp({ quality: 82 });
  }
  // PNG: mantem lossless (so resize)

  const output = await pipeline.toBuffer();
  await writeFile(caminho, output);

  return {
    original: buffer.length,
    comprimido: output.length,
    formato: metadata.format,
    reducao_pct: buffer.length > 0 ? Math.round((1 - output.length / buffer.length) * 100) : 0
  };
}