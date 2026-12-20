import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/top_header.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/customers/customers_screen.dart';
import '../features/lenses/dynamic_lens_screen.dart';
import '../features/frames/frames_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/pos_sales/new_sale_modal.dart';
import '../features/invoices/invoices_screen.dart';
import '../features/sales/sales_dashboard_screen.dart';
import '../features/marketing/marketing_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/staff/staff_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/ai_assistant/ai_assistant_screen.dart';
import '../providers/app_state_provider.dart';
import '../core/theme/app_colors.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  String _activeKey = 'dashboard';
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  void _openNewSaleModal() {
    showDialog(
      context: context,
      builder: (context) => NewSaleModal(
        onOrderCreated: () {
          setState(() => _activeKey = 'invoices');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Order created! Invoice PDF generated successfully.')),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(appStateProvider).currentUser;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 850;

    // Security check: fallback if active feature not allowed
    if (!currentUser.canAccess(_activeKey)) {
      _activeKey = 'customers';
    }

    Widget bodyWidget;
    switch (_activeKey) {
      case 'dashboard':
        bodyWidget = DashboardScreen(
          onOpenNewSale: _openNewSaleModal,
          onNavigate: (key) => setState(() => _activeKey = key),
        );
        break;
      case 'customers':
        bodyWidget = const CustomersScreen();
        break;
      case 'sales':
        bodyWidget = SalesDashboardScreen(
          onOpenNewSale: _openNewSaleModal,
        );
        break;
      case 'invoices':
        bodyWidget = const InvoicesScreen();
        break;
      case 'frames':
        bodyWidget = const FramesScreen();
        break;
      case 'lenses':
        bodyWidget = const DynamicLensScreen();
        break;
      case 'inventory':
        bodyWidget = const InventoryScreen();
        break;
      case 'marketing':
        bodyWidget = const MarketingScreen();
        break;
      case 'reports':
        bodyWidget = const ReportsScreen();
        break;
      case 'ai_assistant':
        bodyWidget = AiAssistantScreen(
          onNavigate: (key) => setState(() => _activeKey = key),
        );
        break;
      case 'staff':
        bodyWidget = const StaffScreen();
        break;
      case 'settings':
        bodyWidget = const SettingsScreen();
        break;
      default:
        bodyWidget = DashboardScreen(
          onOpenNewSale: _openNewSaleModal,
          onNavigate: (key) => setState(() => _activeKey = key),
        );
    }

    int bottomNavIndex;
    switch (_activeKey) {
      case 'dashboard':
        bottomNavIndex = 0;
        break;
      case 'customers':
        bottomNavIndex = 1;
        break;
      case 'sales':
      case 'invoices':
        bottomNavIndex = 2;
        break;
      case 'frames':
        bottomNavIndex = 3;
        break;
      case 'lenses':
        bottomNavIndex = 4;
        break;
      default:
        bottomNavIndex = 0;
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.background,
      drawer: isMobile
          ? Drawer(
              backgroundColor: AppColors.surface,
              child: AppSidebar(
                activeKey: _activeKey,
                onSelectKey: (key) {
                  setState(() => _activeKey = key);
                  Navigator.pop(context); // Close drawer on mobile selection
                },
              ),
            )
          : null,
      bottomNavigationBar: isMobile
          ? Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border, width: 1)),
              ),
              child: BottomNavigationBar(
                currentIndex: bottomNavIndex,
                onTap: (index) {
                  if (index == 5) {
                    _scaffoldKey.currentState?.openDrawer();
                  } else {
                    const keys = ['dashboard', 'customers', 'sales', 'frames', 'lenses'];
                    setState(() => _activeKey = keys[index]);
                  }
                },
                backgroundColor: AppColors.surface,
                selectedItemColor: AppColors.accent,
                unselectedItemColor: AppColors.mutedText,
                type: BottomNavigationBarType.fixed,
                selectedFontSize: 11,
                unselectedFontSize: 10,
                elevation: 0,
                items: const [
                  BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
                  BottomNavigationBarItem(icon: Icon(Icons.people_alt_rounded), label: 'Patients'),
                  BottomNavigationBarItem(icon: Icon(Icons.point_of_sale_rounded), label: 'POS'),
                  BottomNavigationBarItem(icon: Icon(Icons.remove_red_eye_rounded), label: 'Frames'),
                  BottomNavigationBarItem(icon: Icon(Icons.table_chart_rounded), label: 'Lenses'),
                  BottomNavigationBarItem(icon: Icon(Icons.menu_rounded), label: 'More'),
                ],
              ),
            )
          : null,
      body: SafeArea(
        child: Row(
          children: [
            // Desktop Permanent Sidebar
            if (!isMobile)
              AppSidebar(
                activeKey: _activeKey,
                onSelectKey: (key) => setState(() => _activeKey = key),
              ),

            // Main Area (Header + Screen Body)
            Expanded(
              child: Column(
                children: [
                  TopHeader(
                    isMobile: isMobile,
                    onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
                    onOpenNewSale: _openNewSaleModal,
                  ),
                  Expanded(
                    child: Container(
                      color: AppColors.background,
                      child: bodyWidget,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
