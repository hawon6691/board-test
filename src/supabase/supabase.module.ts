import { Module } from '@nestjs/common';
import { SupabaseService } from './supabase.service';

@Module({
  providers: [SupabaseService],
  exports: [SupabaseService], // 다른 모듈에서 쓸 수 있게 내보내기
})
export class SupabaseModule {}