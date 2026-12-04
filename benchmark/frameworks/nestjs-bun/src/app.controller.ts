import { Body, Controller, Get, HttpCode, Param, Post, Res } from '@nestjs/common';
import type { Response } from 'express';
import { DbService } from './db.service';

@Controller('/api/v1')
export class AppController {
  constructor(private readonly db: DbService) {}

  @Get('/ping')
  ping() {
    return { status: 'ok' };
  }

  @Post('/orders/validate')
  @HttpCode(200)
  validate(@Body() body: any, @Res({ passthrough: true }) res: Response) {
    for (const f of ['orderId', 'customerId', 'currency', 'status', 'createdAt']) {
      if (!body?.[f]) { res.status(400); return { error: 'required string field is empty' }; }
    }
    for (const f of ['shippingCountry', 'shippingCity', 'shippingZip']) {
      if (!body?.[f]) { res.status(400); return { error: 'shipping address is incomplete' }; }
    }
    const priority = body?.priority;
    if (!Number.isInteger(priority) || priority < 0 || priority > 9) {
      res.status(400); return { error: 'priority out of range' };
    }
    const items = body?.items;
    if (!Array.isArray(items) || items.length === 0) {
      res.status(400); return { error: 'order must contain at least one item' };
    }
    let subtotal = 0;
    for (const item of items) {
      if (!item?.sku || !Number.isInteger(item.quantity) || item.quantity <= 0 || typeof item.unitPrice !== 'number' || item.unitPrice <= 0) {
        res.status(400); return { error: 'invalid line item' };
      }
      subtotal += item.quantity * item.unitPrice;
    }
    const discount = body.couponCode === 'SAVE10' ? subtotal * 0.10 : 0.0;
    const total = Math.round((subtotal - discount) * 100) / 100;
    return { valid: true, total, currency: body.currency, itemCount: items.length };
  }

  @Get('/users/:id')
  async user(@Param('id') id: string, @Res({ passthrough: true }) res: Response) {
    const uid = parseInt(id, 10);
    if (Number.isNaN(uid)) { res.status(400); return { error: 'invalid id' }; }
    const result = await this.db.pool.query('SELECT id, name, email, active FROM users WHERE id = $1', [uid]);
    if (result.rows.length === 0) { res.status(404); return { error: 'not found' }; }
    const row = result.rows[0];
    return { id: row.id, name: row.name, email: row.email, active: row.active };
  }

  @Post('/audit')
  async audit(@Body() body: any, @Res({ passthrough: true }) res: Response) {
    const client = await this.db.pool.connect();
    try {
      await client.query('BEGIN');
      const result = await client.query(
        'INSERT INTO audit_events(actor, action, metadata, created_at) VALUES ($1, $2, $3, NOW()) RETURNING id',
        [body?.actor ?? '', body?.action ?? '', body?.metadata ?? null],
      );
      await client.query('COMMIT');
      res.status(201);
      return { id: result.rows[0].id };
    } catch (e) {
      await client.query('ROLLBACK');
      throw e;
    } finally {
      client.release();
    }
  }
}
