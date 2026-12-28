/**
 * A photo made small enough for a list, as a PNG. Nothing else of the original stays, such as the place it was taken.
 * Throws when the file is no picture this device can read.
 */
export async function smallPhoto(file: Blob, longest = 640) {
  const photo = await createImageBitmap(file), scale = Math.min(1, longest / Math.max(photo.width, photo.height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(photo.width * scale));
  canvas.height = Math.max(1, Math.round(photo.height * scale));
  const draw = canvas.getContext('2d')!;
  draw.imageSmoothingQuality = 'high';
  draw.drawImage(photo, 0, 0, canvas.width, canvas.height);
  photo.close();
  const png = await new Promise<Blob | null>((done) => canvas.toBlob(done, 'image/png'));
  if (!png) throw new Error('This picture cannot be written');
  return new Uint8Array(await png.arrayBuffer());
}
