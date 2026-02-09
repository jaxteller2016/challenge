pragma solidity 0.7.0;

import "./IERC20.sol";
import "./IMintableToken.sol";
import "./IDividends.sol";
import "./SafeMath.sol";

contract Token is IERC20, IMintableToken, IDividends {
  // ------------------------------------------ //
  // ----- BEGIN: DO NOT EDIT THIS SECTION ---- //
  // ------------------------------------------ //
  using SafeMath for uint256;
  uint256 public totalSupply;
  uint256 public decimals = 18;
  string public name = "Test token";
  string public symbol = "TEST";
  mapping (address => uint256) public balanceOf;
  // ------------------------------------------ //
  // ----- END: DO NOT EDIT THIS SECTION ------ //  
  // ------------------------------------------ //
  mapping (address => uint256) private pendingDividends;
  mapping (address => uint256) private holderIndex; // 1-based index, 0 if absent
  address[] private tokenHolders;
  mapping (address => mapping (address => uint256)) private allowances;

  function _transfer(address from, address to, uint256 value) internal {
    require(to != address(0), "Token: invalid recipient");
    require(balanceOf[from] >= value, "Token: insufficient balance");

    if (value == 0) {
      return;
    }

    balanceOf[from] = balanceOf[from].sub(value);
    balanceOf[to] = balanceOf[to].add(value);

    _syncHolder(from);
    _syncHolder(to);
  }

  function _syncHolder(address account) internal {
    uint256 balance = balanceOf[account];
    uint256 index = holderIndex[account];

    if (balance == 0 && index != 0) {
      uint256 lastIndex = tokenHolders.length;
      if (index != lastIndex) {
        address lastHolder = tokenHolders[lastIndex - 1];
        tokenHolders[index - 1] = lastHolder;
        holderIndex[lastHolder] = index;
      }
      tokenHolders.pop();
      holderIndex[account] = 0;
    } else if (balance > 0 && index == 0) {
      tokenHolders.push(account);
      holderIndex[account] = tokenHolders.length;
    }
  }

  // IERC20

  function allowance(address owner, address spender) external view override returns (uint256) {
    return allowances[owner][spender];
  }

  function transfer(address to, uint256 value) external override returns (bool) {
    _transfer(msg.sender, to, value);
    return true;
  }

  function approve(address spender, uint256 value) external override returns (bool) {
    allowances[msg.sender][spender] = value;
    return true;
  }

  function transferFrom(address from, address to, uint256 value) external override returns (bool) {
    uint256 currentAllowance = allowances[from][msg.sender];
    require(currentAllowance >= value, "Token: allowance exceeded");

    if (value > 0) {
      allowances[from][msg.sender] = currentAllowance.sub(value);
    }

    _transfer(from, to, value);
    return true;
  }

  // IMintableToken

  function mint() external payable override {
    require(msg.value > 0, "Token: zero mint");

    totalSupply = totalSupply.add(msg.value);
    balanceOf[msg.sender] = balanceOf[msg.sender].add(msg.value);
    _syncHolder(msg.sender);
  }

  function burn(address payable dest) external override {
    require(dest != address(0), "Token: invalid destination");

    uint256 balance = balanceOf[msg.sender];
    require(balance > 0, "Token: nothing to burn");

    balanceOf[msg.sender] = 0;
    totalSupply = totalSupply.sub(balance);
    _syncHolder(msg.sender);

    dest.transfer(balance);
  }

  // IDividends

  function getNumTokenHolders() external view override returns (uint256) {
    return tokenHolders.length;
  }

  function getTokenHolder(uint256 index) external view override returns (address) {
    if (index == 0 || index > tokenHolders.length) {
      return address(0);
    }

    return tokenHolders[index - 1];
  }

  function recordDividend() external payable override {
    require(msg.value > 0, "Token: zero dividend");
    require(totalSupply > 0, "Token: empty supply");
    require(tokenHolders.length > 0, "Token: no holders");

    uint256 totalAssigned = 0;
    address lastPayee = address(0);
    uint256 supply = totalSupply;

    for (uint256 i = 0; i < tokenHolders.length; i++) {
      address holder = tokenHolders[i];
      uint256 holderBalance = balanceOf[holder];
      if (holderBalance == 0) {
        continue;
      }

      lastPayee = holder;
      uint256 payout = msg.value.mul(holderBalance).div(supply);
      if (payout > 0) {
        pendingDividends[holder] = pendingDividends[holder].add(payout);
        totalAssigned = totalAssigned.add(payout);
      }
    }

    uint256 remainder = msg.value.sub(totalAssigned);
    if (remainder > 0 && lastPayee != address(0)) {
      pendingDividends[lastPayee] = pendingDividends[lastPayee].add(remainder);
    }
  }

  function getWithdrawableDividend(address payee) external view override returns (uint256) {
    return pendingDividends[payee];
  }

  function withdrawDividend(address payable dest) external override {
    require(dest != address(0), "Token: invalid destination");

    uint256 payableAmount = pendingDividends[msg.sender];
    require(payableAmount > 0, "Token: nothing to withdraw");

    pendingDividends[msg.sender] = 0;
    dest.transfer(payableAmount);
  }
}