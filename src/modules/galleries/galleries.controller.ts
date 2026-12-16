import { Controller } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { GalleriesService } from './galleries.service';

@ApiTags('Galleries')
@Controller('galleries')
export class GalleriesController {
  constructor(private readonly galleriesService: GalleriesService) {}
}
