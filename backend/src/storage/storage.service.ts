import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { createHash, randomUUID } from 'crypto';
import { promises as fs } from 'fs';
import { extname, resolve, sep } from 'path';

const MIME_EXTENSIONS: Record<string, string> = {
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
  'application/pdf': '.pdf',
};

export interface SavedFile {
  key: string;
  sha256: string;
  size: number;
  mimeType: string;
}

@Injectable()
export class StorageService {
  private readonly baseDir: string;

  constructor(config: ConfigService) {
    this.baseDir = resolve(config.get<string>('UPLOAD_DIR') ?? './uploads');
  }

  isAllowedMime(mimeType: string): boolean {
    return Boolean(MIME_EXTENSIONS[mimeType]);
  }

  async save(
    buffer: Buffer,
    mimeType: string,
    originalName = '',
    folder = 'misc',
  ): Promise<SavedFile> {
    if (!this.isAllowedMime(mimeType)) {
      throw new Error(`Type de fichier non autorisé : ${mimeType}`);
    }

    const extension =
      MIME_EXTENSIONS[mimeType] ||
      extname(originalName).toLowerCase().replace(/[^.a-z0-9]/g, '') ||
      '.bin';

    const now = new Date();
    const key = `${folder}/${now.getUTCFullYear()}/${String(
      now.getUTCMonth() + 1,
    ).padStart(2, '0')}/${randomUUID()}${extension}`;

    await this.write(key, buffer);

    return {
      key,
      sha256: createHash('sha256').update(buffer).digest('hex'),
      size: buffer.length,
      mimeType,
    };
  }

  async write(key: string, buffer: Buffer): Promise<void> {
    const fullPath = this.resolveSafe(key);
    await fs.mkdir(resolve(fullPath, '..'), { recursive: true });
    await fs.writeFile(fullPath, buffer);
  }

  async read(key: string): Promise<Buffer> {
    return fs.readFile(this.resolveSafe(key));
  }

  async exists(key: string): Promise<boolean> {
    try {
      await fs.access(this.resolveSafe(key));
      return true;
    } catch {
      return false;
    }
  }

  private resolveSafe(key: string): string {
    const fullPath = resolve(this.baseDir, key);
    if (fullPath !== this.baseDir && !fullPath.startsWith(this.baseDir + sep)) {
      throw new Error('Chemin de stockage invalide.');
    }
    return fullPath;
  }
}
