import { Injectable, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { Pool } from 'pg';

@Injectable()
export class DbService implements OnModuleInit, OnModuleDestroy {
  pool!: Pool;

  async onModuleInit() {
    this.pool = new Pool({
      host: process.env.DB_HOST || 'localhost',
      port: parseInt(process.env.DB_PORT || '5432', 10),
      database: process.env.DB_NAME || 'benchdb',
      user: process.env.DB_USER || 'bench',
      password: process.env.DB_PASS || 'benchpassword',
      max: 20,
      min: 20,
    });
  }

  async onModuleDestroy() {
    await this.pool.end();
  }
}
