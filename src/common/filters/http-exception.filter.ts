import {
  ArgumentsHost,
  Catch,
  ExceptionFilter,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import { Request, Response } from 'express';

/**
 * Global exception filter returning a uniform JSON error payload for HTTP,
 * Prisma, and unexpected runtime errors.
 */
@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  private readonly logger = new Logger(AllExceptionsFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse<Response>();
    const request = ctx.getRequest<Request>();

    const { statusCode, message, error } = this.resolveException(exception);

    if (statusCode >= HttpStatus.INTERNAL_SERVER_ERROR) {
      this.logger.error(
        `[${request.method}] ${request.url} -> ${statusCode}`,
        exception instanceof Error ? exception.stack : String(exception),
      );
    }

    response.status(statusCode).json({
      success: false,
      statusCode,
      error,
      message,
      path: request.url,
      timestamp: new Date().toISOString(),
    });
  }

  private resolveException(exception: unknown): {
    statusCode: number;
    message: string | string[];
    error: string;
  } {
    if (exception instanceof HttpException) {
      const statusCode = exception.getStatus();
      const res = exception.getResponse();

      if (typeof res === 'string') {
        return { statusCode, message: res, error: exception.name };
      }

      if (typeof res === 'object' && res !== null) {
        const body = res as Record<string, unknown>;
        return {
          statusCode,
          message:
            (body.message as string | string[] | undefined) ??
            exception.message,
          error: (body.error as string | undefined) ?? exception.name,
        };
      }
    }

    // Handle common Prisma error codes without coupling to generated client types
    if (
      typeof exception === 'object' &&
      exception !== null &&
      'code' in exception &&
      typeof (exception as { code: unknown }).code === 'string'
    ) {
      const code = (exception as { code: string }).code;
      if (code === 'P2002') {
        return {
          statusCode: HttpStatus.CONFLICT,
          message: '이미 존재하는 리소스입니다.',
          error: 'Conflict',
        };
      }
      if (code === 'P2025') {
        return {
          statusCode: HttpStatus.NOT_FOUND,
          message: '요청한 리소스를 찾을 수 없습니다.',
          error: 'Not Found',
        };
      }
    }

    return {
      statusCode: HttpStatus.INTERNAL_SERVER_ERROR,
      message: '서버 내부 오류가 발생했습니다.',
      error: 'Internal Server Error',
    };
  }
}
