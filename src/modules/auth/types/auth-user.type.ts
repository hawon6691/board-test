export interface JwtPayload {
  sub: string;
  email: string;
  role: string;
}

export interface AuthUser {
  id: bigint;
  email: string;
  nickname: string;
  role: string;
}