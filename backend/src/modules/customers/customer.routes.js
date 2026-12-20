import { Router } from 'express';
import { customerController } from './customer.controller.js';
import { authenticate } from '../../middlewares/authenticate.js';
import { authorize } from '../../middlewares/authorize.js';

const router = Router();

// All customer endpoints require authentication
router.use(authenticate);

router.get('/', customerController.listCustomers);
router.post('/', customerController.createCustomer);
router.get('/:id', customerController.getCustomerById);
router.patch('/:id', customerController.updateCustomer);
router.patch('/:id/archive', authorize(['owner']), customerController.archiveCustomer);
router.patch('/:id/unarchive', authorize(['owner']), customerController.unarchiveCustomer);
router.delete('/:id', authorize(['owner']), customerController.deleteCustomer);

export default router;
