import { Router } from 'express';
import { orderController } from './order.controller.js';
import { authenticate } from '../../middlewares/authenticate.js';
import { authorize } from '../../middlewares/authorize.js';

const router = Router();

router.use(authenticate);

router.get('/', orderController.listOrders);
router.post('/', orderController.createOrder);

// Reports (must be registered before /:id)
router.get('/reports/cancellation-loss', orderController.getCancellationLossReport);

// Order specific actions
router.get('/:id', orderController.getOrderById);
router.post('/:id/payments', orderController.recordPayment);
router.patch('/:id/delivery', orderController.updateDeliveryStatus);
router.post('/:id/cancel', authorize(['owner']), orderController.cancelOrder);
router.post('/:id/refunds', authorize(['owner']), orderController.issueRefund);
router.post('/:id/losses', authorize(['owner']), orderController.recordLoss);
router.patch('/:id/losses/:lossId/approval', authorize(['owner']), orderController.approveLoss);
router.post('/:id/losses/:lossId/reverse', authorize(['owner']), orderController.reverseLoss);
router.delete('/:id', authorize(['owner']), orderController.deleteOrder);

export default router;

