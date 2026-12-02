import { Request, Response, NextFunction } from 'express';
import { getDataMartRefreshStatus, triggerDataMartRefresh } from '../services/datamart.service';

export class DataMartController {
  refresh = async (_req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const result = await triggerDataMartRefresh();
      res.status(202).json({ success: true, data: result });
    } catch (error) {
      next(error);
    }
  };

  status = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const result = await getDataMartRefreshStatus(req.params.runId);
      res.json({ success: true, data: result });
    } catch (error) {
      next(error);
    }
  };
}
