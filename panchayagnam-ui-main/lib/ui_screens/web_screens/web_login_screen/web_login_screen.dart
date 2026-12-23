import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'package:easy_trade_web/constants/colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../app_route/app_route.dart';
import '../../../app_route/user_session.dart';
import '../../../bloc/auth_bloc/auth_event.dart';
import '../../../bloc/auth_bloc/auth_state.dart';
import '../../../bloc/auth_bloc/authbloc.dart';
import '../../../reusable_widets/web_forgot_screen.dart';
import '../../../service/service_class.dart';
import '../../../service/copy_trading_engine.dart';
import '../web_register_screen/web_register_screen.dart';

class SignInScreen extends StatefulWidget {
  final String? initialPhone;

  const SignInScreen({super.key, this.initialPhone});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen>
    with SingleTickerProviderStateMixin {
  bool _obscurePassword = true;
  late AnimationController _entryController;
  late Animation<double> _rightPanelSlide;
  late Animation<double> _rightPanelFade;

  @override
  void initState() {
    super.initState();
    ServiceClass.warmUpBackend();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _rightPanelSlide = Tween<double>(begin: 30, end: 0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.2, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _rightPanelFade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.2, 1.0, curve: Curves.easeOut),
      ),
    );
    _entryController.forward();
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 850;
    return Scaffold(
      backgroundColor: Colors.white,
      body: isMobile
          ? SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _MobileSignInBanner(),
                    _RightSignInPanel(
                      obscurePassword: _obscurePassword,
                      initialPhone: widget.initialPhone,
                      onTogglePassword: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ],
                ),
              ),
            )
          : Row(
              children: [
                // Left Panel (AutoTrader Hero) - 52% width
                Expanded(flex: 52, child: _LeftHeroPanel()),
                // Right Panel (Clean Sign In Form) - 48% width
                Expanded(
                  flex: 48,
                  child: AnimatedBuilder(
                    animation: _entryController,
                    builder: (context, child) => Opacity(
                      opacity: _rightPanelFade.value,
                      child: Transform.translate(
                        offset: Offset(_rightPanelSlide.value, 0),
                        child: child,
                      ),
                    ),
                    child: Center(
                      child: _RightSignInPanel(
                        obscurePassword: _obscurePassword,
                        initialPhone: widget.initialPhone,
                        onTogglePassword: () =>
                            setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MobileSignInBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF064E3B), Color(0xFF022C22), Color(0xFF011610)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF10B981), Color(0xFF059669)],
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Center(
              child: Icon(Icons.auto_graph_rounded, color: Colors.white, size: 19),
            ),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PANCHAYAGNAM',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
              ),
              Text(
                'Investments · Multi-Broker Copy Trading',
                style: TextStyle(
                  color: Color(0xFFA7F3D0),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Left Hero Panel (Exact AutoTrader Web Design) ─────────────────────────────

class _LeftHeroPanel extends StatefulWidget {
  @override
  State<_LeftHeroPanel> createState() => _LeftHeroPanelState();
}

class _LeftHeroPanelState extends State<_LeftHeroPanel>
    with SingleTickerProviderStateMixin {
  late AnimationController _waveCtrl;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const List<({String sym, String seg, bool isBull})> heroSymbols = [
      (sym: 'NIFTY 50', seg: 'INDEX', isBull: true),
      (sym: 'BANKNIFTY', seg: 'INDEX', isBull: true),
      (sym: 'SENSEX', seg: 'BSE', isBull: true),
      (sym: 'CRUDEOILM', seg: 'MCX ENERGY', isBull: false),
      (sym: 'NATGASMINI', seg: 'MCX ENERGY', isBull: true),
      (sym: 'GOLDM', seg: 'MCX BULLION', isBull: true),
      (sym: 'SILVERM', seg: 'MCX BULLION', isBull: true),
      (sym: 'COPPER', seg: 'MCX METAL', isBull: true),
      (sym: 'RELIANCE', seg: 'NSE EQ', isBull: true),
      (sym: 'HDFCBANK', seg: 'NSE EQ', isBull: false),
    ];

    return Stack(
      fit: StackFit.expand,
      children: [
        // Full-Page Edge-to-Edge Bull vs Bear Background Artwork
        Positioned.fill(
          child: Image.asset(
            'assets/images/bull_vs_bear.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
          ),
        ),

        // Rich Semi-Transparent Teal-Navy Gradient Scrim so White Matter & Symbols Read Crisply Over Full-Bleed Bull & Bear
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF02161E).withOpacity(0.76),
                  const Color(0xFF03232E).withOpacity(0.42),
                  const Color(0xFF011319).withOpacity(0.84),
                ],
                stops: const [0.0, 0.48, 1.0],
              ),
            ),
          ),
        ),

        // Subtle Grid texture overlay
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.35,
              child: CustomPaint(painter: _AutoTraderGridPainter()),
            ),
          ),
        ),

        // Animated glowing financial mountain line graph at bottom
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 120,
          child: AnimatedBuilder(
            animation: _waveCtrl,
            builder: (context, _) => CustomPaint(
              painter: _FinancialWavePainter(phase: _waveCtrl.value * 2 * math.pi),
            ),
          ),
        ),

        // Foreground Copy & Trading Symbols Overlaid Across the Full-Page Bull & Bear Canvas
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0.0, constraints.maxHeight - 56),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top Branding Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF021822).withOpacity(0.78),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF22D3EE).withOpacity(0.6)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.trending_up, color: Color(0xFF34D399), size: 16),
                        SizedBox(width: 6),
                        Text(
                          'PANCHAYAGNAM INVESTMENTS · INSTITUTIONAL AUTO TRADING',
                          style: TextStyle(
                            color: Color(0xFFA5F3FC),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Bottom-Center Matter & Live Symbols Strip Over Full Bull & Bear
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Multi-broker multi-client.\nAuto trading one live screen.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 38,
                          fontWeight: FontWeight.w900,
                          height: 1.12,
                          letterSpacing: -0.8,
                          shadows: [
                            Shadow(color: Colors.black87, blurRadius: 16, offset: Offset(0, 2)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Execute seamlessly across all connected Demats on one real-time screen with auto Target & Stop-Loss protection.',
                        style: TextStyle(
                          color: Color(0xFFE0F2FE),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                          shadows: [
                            Shadow(color: Colors.black87, blurRadius: 10, offset: Offset(0, 1)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Active Trading Symbols Overlaid Directly on Bull vs Bear Canvas
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: heroSymbols.map((item) {
                          final accent = item.isBull ? const Color(0xFF34D399) : const Color(0xFFF87171);
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF02161E).withOpacity(0.78),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: accent.withOpacity(0.55)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.isBull ? Icons.north_east_rounded : Icons.south_east_rounded,
                                  size: 13,
                                  color: accent,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  item.sym,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  item.seg,
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _buildPill('• Multi-account monitoring'),
                          _buildPill('• Parent-Children Trading'),
                          _buildPill('• Daily Auto-Exit Protection'),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Bottom Footer Contact Line
                  Wrap(
                    spacing: 20,
                    runSpacing: 6,
                    children: [
                      Text(
                        'Panchayagnam',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.92),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '9390076827',
                        style: TextStyle(
                          color: const Color(0xFFCBD5E1).withOpacity(0.95),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        'support@panchayagnam.com',
                        style: TextStyle(
                          color: const Color(0xFFCBD5E1).withOpacity(0.95),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF064E3B).withOpacity(0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF34D399).withOpacity(0.6),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF022C22).withOpacity(0.4),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFFECFDF5),
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

// ─── Financial Wave Line Painter ──────────────────────────────────────────────

class _FinancialWavePainter extends CustomPainter {
  final double phase;
  _FinancialWavePainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path();
    final fillPath = Path();

    // Create a smooth financial market wave with peaks
    final points = <Offset>[
      Offset(0, h * 0.75),
      Offset(w * 0.12, h * (0.65 + 0.05 * math.sin(phase))),
      Offset(w * 0.24, h * (0.80 + 0.04 * math.cos(phase))),
      Offset(w * 0.38, h * (0.55 + 0.06 * math.sin(phase + 1))),
      Offset(w * 0.52, h * (0.72 + 0.05 * math.cos(phase + 1))),
      Offset(w * 0.68, h * (0.45 + 0.07 * math.sin(phase + 2))),
      Offset(w * 0.82, h * (0.60 + 0.05 * math.cos(phase + 2))),
      Offset(w, h * (0.40 + 0.05 * math.sin(phase + 3))),
    ];

    path.moveTo(points.first.dx, points.first.dy);
    fillPath.moveTo(0, h);
    fillPath.lineTo(points.first.dx, points.first.dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      final midY = (p0.dy + p1.dy) / 2;
      path.quadraticBezierTo(p0.dx, p0.dy, midX, midY);
      fillPath.quadraticBezierTo(p0.dx, p0.dy, midX, midY);
    }
    path.lineTo(points.last.dx, points.last.dy);
    fillPath.lineTo(points.last.dx, points.last.dy);
    fillPath.lineTo(w, h);
    fillPath.close();

    // Soft gradient fill under the wave
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF10B981).withOpacity(0.3),
          const Color(0xFF047857).withOpacity(0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.fill;
    canvas.drawPath(fillPath, fillPaint);

    // Glowing green line stroke
    final linePaint = Paint()
      ..color = const Color(0xFF34D399)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(_FinancialWavePainter oldDelegate) => true;
}

// ─── Grid Painter ─────────────────────────────────────────────────────────────

class _AutoTraderGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF34D399).withOpacity(0.07)
      ..strokeWidth = 1.0;

    const spacing = 48.0;
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_AutoTraderGridPainter oldDelegate) => false;
}

// ─── Right Sign In Panel (Exact AutoTrader Web Design) ─────────────────────────

class _RightSignInPanel extends StatefulWidget {
  final bool obscurePassword;
  final String? initialPhone;
  final VoidCallback onTogglePassword;

  const _RightSignInPanel({
    required this.obscurePassword,
    this.initialPhone,
    required this.onTogglePassword,
  });

  @override
  State<_RightSignInPanel> createState() => _RightSignInPanelState();
}

class _RightSignInPanelState extends State<_RightSignInPanel> {
  final _formKey = GlobalKey<FormState>();
  final _loginIdCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialPhone != null && widget.initialPhone!.trim().isNotEmpty) {
      final digits = widget.initialPhone!.replaceAll(RegExp(r'[^0-9]'), '');
      _loginIdCtrl.text = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    }
  }

  @override
  void dispose() {
    _loginIdCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _submitLogin() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthBloc>().add(
      LoginRequested(
        phoneNumber: _loginIdCtrl.text.trim(),
        mpin: _passwordCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is LoginSuccess) {
          UserSession().set(
            token: state.token,
            role: state.role,
            fullName: state.fullName,
            email: state.email,
            phoneNumber: state.phoneNumber,
            userId: state.userId,
          );
          CopyTradingEngine().fetchServerChildAccountsAndBalances();
          context.go(AppRoutes.dashboard);
        } else if (state is AuthError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );
        }
      },
      builder: (context, state) {
        final isLoading = state is AuthLoading;

        final isCompact = MediaQuery.sizeOf(context).width < 850;
        return Container(
          color: Colors.white,
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 20 : 56,
                    vertical: isCompact ? 24 : 32,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // WELCOME BACK uppercase label
                          const Text(
                            'WELCOME BACK',
                            style: TextStyle(
                              color: Color(0xFF059669),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Sign In headline
                          const Text(
                            'Sign In',
                            style: TextStyle(
                              color: Color(0xFF064E3B),
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Subtitle
                          const Text(
                            'Access your accounts on one real-time screen.',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 32),

                          // Mobile Number Input
                          TextFormField(
                            controller: _loginIdCtrl,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Please enter your 10-digit mobile number';
                              }
                              if (v.trim().length != 10) {
                                return 'Mobile number must be exactly 10 digits';
                              }
                              return null;
                            },
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF064E3B),
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Enter 10-digit Mobile Number',
                              hintStyle: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 13.5,
                              ),
                              prefixIcon: const Icon(
                                Icons.phone_android_rounded,
                                size: 18,
                                color: Color(0xFF059669),
                              ),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFF059669), width: 1.8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // MPIN Password Input
                          TextFormField(
                              controller: _passwordCtrl,
                              obscureText: widget.obscurePassword,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!isLoading) _submitLogin();
                              },
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Please enter your MPIN';
                                }
                                if (v.trim().length != 4) {
                                  return 'MPIN must be exactly 4 digits';
                                }
                                return null;
                              },
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF064E3B),
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Enter 4-digit MPIN',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 13.5,
                                ),
                                prefixIcon: const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 18,
                                  color: Color(0xFF059669),
                                ),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                                suffixIcon: InkWell(
                                  onTap: widget.onTogglePassword,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Icon(
                                    widget.obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: const Color(0xFF94A3B8),
                                    size: 19,
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(color: Color(0xFF059669), width: 1.8),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Forgot or Reset Password?
                            Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => BlocProvider(
                                        create: (_) => AuthBloc(),
                                        child: const WebForgotMpinScreen(),
                                      ),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'Forgot or Reset Password?',
                                  style: TextStyle(
                                    color: Color(0xFF059669),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),

                          // Sign In Button
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              onPressed: isLoading ? null : _submitLogin,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                disabledBackgroundColor: const Color(0xFFA7F3D0),
                                elevation: 2,
                                shadowColor: const Color(0xFF059669).withOpacity(0.35),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Sign In',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // ─── new here? ─── Divider
                          Row(
                            children: [
                              const Expanded(
                                child: Divider(color: Color(0xFFE2E8F0), thickness: 1),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Text(
                                  'new here?',
                                  style: TextStyle(
                                    color: const Color(0xFF64748B).withOpacity(0.9),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const Expanded(
                                child: Divider(color: Color(0xFFE2E8F0), thickness: 1),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Register Button
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider(
                                      create: (_) => AuthBloc(),
                                      child: const WebRegisterScreen(),
                                    ),
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFECFDF5),
                                side: const BorderSide(color: Color(0xFFA7F3D0), width: 1.2),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'Register',
                                style: TextStyle(
                                  color: Color(0xFF059669),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 36),

                          // Disclaimer Footer
                          const Center(
                            child: Text(
                              'Automated or AI-agent use of this site is not permitted.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom right subtle security badge
              Positioned(
                bottom: 16,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield_outlined, size: 14, color: Color(0xFF059669)),
                      SizedBox(width: 4),
                      Text(
                        'SSL Protected',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}