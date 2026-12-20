import { Router } from 'express';
import { inventoryController } from './inventory.controller.js';
import { authenticate } from '../../middlewares/authenticate.js';

const router = Router();

router.use(authenticate);

router.get('/frames', inventoryController.listFrames);
router.post('/frames', inventoryController.createFrame);
router.get('/frames/:id', inventoryController.getFrameById);
router.patch('/frames/:id', inventoryController.updateFrame);
router.patch('/frames/:id/stock', inventoryController.adjustStock);
router.delete('/frames/:id', inventoryController.deleteFrame);

router.get('/stock-logs', inventoryController.listStockLogs);

export default router;
