import { Role } from '@prisma/client';

export interface AuthUser {
  id: string;
  role: Role;
  fullName: string;
  phone: string;
  email: string | null;
}
