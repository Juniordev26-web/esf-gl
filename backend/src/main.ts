import 'reflect-metadata';
import { ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import helmet from 'helmet';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  app.setGlobalPrefix('api');

  // En-têtes de sécurité HTTP (HSTS, no-sniff, frameguard, referrer-policy…).
  // La CSP est désactivée : l'API ne sert que du JSON et des PDF.
  app.use(
    helmet({
      contentSecurityPolicy: false,
      crossOriginResourcePolicy: { policy: 'cross-origin' },
    }),
  );

  // Origines navigateur autorisées. Les applications mobiles n'envoient pas
  // d'en-tête Origin : elles restent autorisées. En développement, localhost
  // est accepté pour Flutter Web. La valeur de repli couvre le site de
  // téléchargement Render si ALLOWED_ORIGINS n'est pas encore configuré.
  const allowedOrigins = (
    process.env.ALLOWED_ORIGINS ?? 'https://esf-gl-download.onrender.com'
  )
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  const localhostPattern = /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

  app.enableCors({
    origin: (origin, callback) => {
      if (!origin) return callback(null, true);
      if (allowedOrigins.includes(origin)) return callback(null, true);
      if (
        process.env.NODE_ENV !== 'production' &&
        localhostPattern.test(origin)
      ) {
        return callback(null, true);
      }
      return callback(null, false);
    },
    credentials: true,
    methods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'Accept'],
    maxAge: 86_400,
  });

  // Derrière le proxy Render : permet de récupérer la vraie IP client
  // (utile pour la limitation de débit et le journal d'audit).
  const express = app.getHttpAdapter().getInstance();
  express.set('trust proxy', 1);
  express.disable('x-powered-by');

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      forbidNonWhitelisted: true,
    }),
  );
  app.enableShutdownHooks();

  const port = Number(process.env.PORT ?? 3000);
  await app.listen(port, '0.0.0.0');
  console.log(`ESF-GL API prête : http://localhost:${port}/api`);
}

void bootstrap();
